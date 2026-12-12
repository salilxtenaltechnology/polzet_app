package com.polzet_app

import android.graphics.Bitmap
import android.graphics.SurfaceTexture
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.os.Build
import android.view.Surface
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import kotlin.math.max
import kotlin.math.min

/**
 * Lossless rotation (via muxer orientation hint), thumbnail extraction,
 * and GLES center-crop + rotation + color-matrix transcoder for MP4 files.
 */
object VideoCropTranscoder {

    fun extractThumbnail(inputPath: String): ByteArray? {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(inputPath)
            val bitmap = retriever.getFrameAtTime(0L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: return null
            val maxDim = 220
            val w = bitmap.width
            val h = bitmap.height
            val scaled = if (w > maxDim || h > maxDim) {
                val scale = maxDim.toFloat() / max(w, h).toFloat()
                Bitmap.createScaledBitmap(
                    bitmap,
                    max(1, (w * scale).toInt()),
                    max(1, (h * scale).toInt()),
                    true
                ).also {
                    if (it != bitmap) bitmap.recycle()
                }
            } else {
                bitmap
            }
            val stream = ByteArrayOutputStream()
            scaled.compress(Bitmap.CompressFormat.JPEG, 80, stream)
            scaled.recycle()
            stream.toByteArray()
        } catch (_: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }
    }

    fun rotateLossless(inputPath: String, outputPath: String, degrees: Int): String {
        val retriever = MediaMetadataRetriever()
        val existingRotation = try {
            retriever.setDataSource(inputPath)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)
                ?.toIntOrNull() ?: 0
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }

        val targetRotation = ((existingRotation + degrees) % 360 + 360) % 360
        val outFile = File(outputPath)
        if (outFile.exists()) outFile.delete()

        val extractor = MediaExtractor()
        var muxer: MediaMuxer? = null
        var muxerStarted = false

        try {
            extractor.setDataSource(inputPath)
            muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            muxer.setOrientationHint(targetRotation)

            val trackIndexMap = HashMap<Int, Int>(extractor.trackCount)
            var maxBufferSize = 1024 * 1024

            for (i in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("video/") || mime.startsWith("audio/")) {
                    extractor.selectTrack(i)
                    val dstIndex = muxer.addTrack(format)
                    trackIndexMap[i] = dstIndex
                    if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                        val size = format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE)
                        if (size > maxBufferSize) maxBufferSize = size
                    }
                }
            }

            muxer.start()
            muxerStarted = true

            val buffer = ByteBuffer.allocate(maxBufferSize)
            val bufferInfo = MediaCodec.BufferInfo()

            while (true) {
                bufferInfo.offset = 0
                bufferInfo.size = extractor.readSampleData(buffer, 0)
                if (bufferInfo.size < 0) break
                bufferInfo.presentationTimeUs = extractor.sampleTime
                val sampleFlags = extractor.sampleFlags
                bufferInfo.flags = if ((sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                    MediaCodec.BUFFER_FLAG_KEY_FRAME
                } else {
                    0
                }
                val dstTrack = trackIndexMap[extractor.sampleTrackIndex]
                if (dstTrack != null) {
                    muxer.writeSampleData(dstTrack, buffer, bufferInfo)
                }
                extractor.advance()
            }
        } finally {
            try {
                if (muxerStarted) muxer?.stop()
            } catch (_: Exception) {
            }
            try {
                muxer?.release()
            } catch (_: Exception) {
            }
            try {
                extractor.release()
            } catch (_: Exception) {
            }
        }

        return outputPath
    }

    fun cropAndRotate(
        inputPath: String,
        outputPath: String,
        degrees: Int,
        targetAspectRatio: Double,
        colorMatrix: FloatArray? = null
    ): String {
        val retriever = MediaMetadataRetriever()
        val rawWidth: Int
        val rawHeight: Int
        val existingRotation: Int
        try {
            retriever.setDataSource(inputPath)
            rawWidth = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
                ?.toIntOrNull() ?: 0
            rawHeight = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
                ?.toIntOrNull() ?: 0
            existingRotation = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)
                ?.toIntOrNull() ?: 0
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }

        val hasColorMatrix = colorMatrix != null && colorMatrix.size == 20
        if (rawWidth <= 0 || rawHeight <= 0 || (targetAspectRatio <= 0.0 && !hasColorMatrix)) {
            return rotateLossless(inputPath, outputPath, degrees)
        }

        val totalDegrees = ((existingRotation + degrees) % 360 + 360) % 360
        val uprightW = if (totalDegrees == 90 || totalDegrees == 270) rawHeight else rawWidth
        val uprightH = if (totalDegrees == 90 || totalDegrees == 270) rawWidth else rawHeight
        val uprightRatio = uprightW.toDouble() / uprightH.toDouble()

        val cropScaleX: Float
        val cropScaleY: Float
        var outW: Int
        var outH: Int
        if (targetAspectRatio <= 0.0) {
            cropScaleX = 1.0f
            cropScaleY = 1.0f
            outW = uprightW
            outH = uprightH
        } else if (uprightRatio > targetAspectRatio) {
            cropScaleX = (targetAspectRatio / uprightRatio).toFloat()
            cropScaleY = 1.0f
            outH = uprightH
            outW = (uprightH * targetAspectRatio).toInt()
        } else {
            cropScaleX = 1.0f
            cropScaleY = (uprightRatio / targetAspectRatio).toFloat()
            outW = uprightW
            outH = (uprightW / targetAspectRatio).toInt()
        }

        val maxSide = 1280
        val largest = max(outW, outH)
        if (largest > maxSide) {
            val scale = maxSide.toDouble() / largest.toDouble()
            outW = (outW * scale).toInt()
            outH = (outH * scale).toInt()
        }
        outW = max(16, outW and 1.inv())
        outH = max(16, outH and 1.inv())

        val outFile = File(outputPath)
        if (outFile.exists()) outFile.delete()

        val videoExtractor = MediaExtractor()
        val audioExtractor = MediaExtractor()
        var decoder: MediaCodec? = null
        var encoder: MediaCodec? = null
        var muxer: MediaMuxer? = null
        var muxerStarted = false
        var eglState: EglSurfaceRenderer? = null
        var decoderOutputSurface: Surface? = null
        var decoderSurfaceTexture: SurfaceTexture? = null

        try {
            videoExtractor.setDataSource(inputPath)
            var videoTrackIndex = -1
            var inputVideoFormat: MediaFormat? = null
            for (i in 0 until videoExtractor.trackCount) {
                val format = videoExtractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("video/")) {
                    videoTrackIndex = i
                    inputVideoFormat = format
                    break
                }
            }
            if (videoTrackIndex < 0 || inputVideoFormat == null) {
                throw IllegalStateException("No video track found")
            }
            videoExtractor.selectTrack(videoTrackIndex)

            audioExtractor.setDataSource(inputPath)
            var audioTrackIndex = -1
            var inputAudioFormat: MediaFormat? = null
            for (i in 0 until audioExtractor.trackCount) {
                val format = audioExtractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    audioTrackIndex = i
                    inputAudioFormat = format
                    break
                }
            }
            if (audioTrackIndex >= 0) {
                audioExtractor.selectTrack(audioTrackIndex)
            }

            val outputFormat = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, outW, outH).apply {
                setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
                setInteger(MediaFormat.KEY_BIT_RATE, min(6_000_000, max(1_500_000, outW * outH * 4)))
                setInteger(MediaFormat.KEY_FRAME_RATE, 30)
                setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
            }

            encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
            encoder.configure(outputFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            val encoderInputSurface = encoder.createInputSurface()
            encoder.start()

            eglState = EglSurfaceRenderer(
                encoderInputSurface, cropScaleX, cropScaleY, totalDegrees, colorMatrix
            )
            decoderSurfaceTexture = eglState.surfaceTexture
            decoderOutputSurface = Surface(decoderSurfaceTexture)

            val videoMime = inputVideoFormat.getString(MediaFormat.KEY_MIME)!!
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                inputVideoFormat.containsKey(MediaFormat.KEY_ROTATION)
            ) {
                inputVideoFormat.setInteger(MediaFormat.KEY_ROTATION, 0)
            }
            decoder = MediaCodec.createDecoderByType(videoMime)
            decoder.configure(inputVideoFormat, decoderOutputSurface, null, 0)
            decoder.start()

            muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            var muxerVideoTrack = -1
            var muxerAudioTrack = -1

            val decoderBufferInfo = MediaCodec.BufferInfo()
            val encoderBufferInfo = MediaCodec.BufferInfo()
            var inputDone = false
            var decoderDone = false
            var encoderDone = false
            val timeoutUs = 10_000L

            while (!encoderDone) {
                if (!inputDone) {
                    val inBufIndex = decoder.dequeueInputBuffer(timeoutUs)
                    if (inBufIndex >= 0) {
                        val inBuf = decoder.getInputBuffer(inBufIndex)!!
                        val sampleSize = videoExtractor.readSampleData(inBuf, 0)
                        if (sampleSize < 0) {
                            decoder.queueInputBuffer(
                                inBufIndex, 0, 0, 0L, MediaCodec.BUFFER_FLAG_END_OF_STREAM
                            )
                            inputDone = true
                        } else {
                            decoder.queueInputBuffer(
                                inBufIndex, 0, sampleSize, videoExtractor.sampleTime, 0
                            )
                            videoExtractor.advance()
                        }
                    }
                }

                if (!decoderDone) {
                    val outStatus = decoder.dequeueOutputBuffer(decoderBufferInfo, timeoutUs)
                    if (outStatus >= 0) {
                        val doRender = decoderBufferInfo.size > 0
                        decoder.releaseOutputBuffer(outStatus, doRender)
                        if (doRender) {
                            eglState.awaitAndDrawFrame(decoderBufferInfo.presentationTimeUs)
                        }
                        if ((decoderBufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            decoderDone = true
                            encoder.signalEndOfInputStream()
                        }
                    }
                }

                while (true) {
                    val encStatus = encoder.dequeueOutputBuffer(encoderBufferInfo, timeoutUs)
                    if (encStatus == MediaCodec.INFO_TRY_AGAIN_LATER) {
                        break
                    } else if (encStatus == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        if (!muxerStarted) {
                            muxerVideoTrack = muxer.addTrack(encoder.outputFormat)
                            if (inputAudioFormat != null) {
                                muxerAudioTrack = muxer.addTrack(inputAudioFormat)
                            }
                            muxer.start()
                            muxerStarted = true
                        }
                    } else if (encStatus >= 0) {
                        val encodedData = encoder.getOutputBuffer(encStatus)
                        if (encodedData != null &&
                            (encoderBufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 &&
                            encoderBufferInfo.size > 0 &&
                            muxerStarted
                        ) {
                            encodedData.position(encoderBufferInfo.offset)
                            encodedData.limit(encoderBufferInfo.offset + encoderBufferInfo.size)
                            muxer.writeSampleData(muxerVideoTrack, encodedData, encoderBufferInfo)
                        }
                        encoder.releaseOutputBuffer(encStatus, false)
                        if ((encoderBufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            encoderDone = true
                            break
                        }
                    }
                }
            }

            if (muxerStarted && muxerAudioTrack >= 0) {
                val audioBufSize = if (inputAudioFormat?.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE) == true) {
                    max(64 * 1024, inputAudioFormat.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE))
                } else {
                    256 * 1024
                }
                val audioBuffer = ByteBuffer.allocate(audioBufSize)
                val audioInfo = MediaCodec.BufferInfo()
                while (true) {
                    audioInfo.offset = 0
                    audioInfo.size = audioExtractor.readSampleData(audioBuffer, 0)
                    if (audioInfo.size < 0) break
                    audioInfo.presentationTimeUs = audioExtractor.sampleTime
                    audioInfo.flags = if ((audioExtractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                        MediaCodec.BUFFER_FLAG_KEY_FRAME
                    } else {
                        0
                    }
                    muxer.writeSampleData(muxerAudioTrack, audioBuffer, audioInfo)
                    audioExtractor.advance()
                }
            }
        } finally {
            try {
                decoder?.stop()
                decoder?.release()
            } catch (_: Exception) {
            }
            try {
                encoder?.stop()
                encoder?.release()
            } catch (_: Exception) {
            }
            try {
                decoderOutputSurface?.release()
            } catch (_: Exception) {
            }
            try {
                eglState?.release()
            } catch (_: Exception) {
            }
            try {
                if (muxerStarted) muxer?.stop()
            } catch (_: Exception) {
            }
            try {
                muxer?.release()
            } catch (_: Exception) {
            }
            try {
                videoExtractor.release()
            } catch (_: Exception) {
            }
            try {
                audioExtractor.release()
            } catch (_: Exception) {
            }
        }

        return outputPath
    }

    private class EglSurfaceRenderer(
        outputSurface: Surface,
        private val cropScaleX: Float,
        private val cropScaleY: Float,
        private val rotationDegrees: Int,
        private val colorMatrix: FloatArray?
    ) : SurfaceTexture.OnFrameAvailableListener {

        private val frameSync = Object()
        private var frameAvailable = false

        private val eglDisplay: EGLDisplay
        private val eglContext: EGLContext
        private val eglSurface: EGLSurface
        private val textureId: Int
        val surfaceTexture: SurfaceTexture

        private val program: Int
        private val posHandle: Int
        private val stMatrixHandle: Int
        private val cropScaleHandle: Int
        private val rotationHandle: Int
        private val hasColorMatrixHandle: Int
        private val colorRow0Handle: Int
        private val colorRow1Handle: Int
        private val colorRow2Handle: Int
        private val colorOffsetHandle: Int
        private val stMatrix = FloatArray(16)
        private val vertexBuffer: FloatBuffer

        init {
            eglDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
            val version = IntArray(2)
            EGL14.eglInitialize(eglDisplay, version, 0, version, 1)

            val attribList = intArrayOf(
                EGL14.EGL_RED_SIZE, 8,
                EGL14.EGL_GREEN_SIZE, 8,
                EGL14.EGL_BLUE_SIZE, 8,
                EGL14.EGL_ALPHA_SIZE, 8,
                EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
                0x3142, 1,
                EGL14.EGL_NONE
            )
            val configs = arrayOfNulls<EGLConfig>(1)
            val numConfigs = IntArray(1)
            EGL14.eglChooseConfig(eglDisplay, attribList, 0, configs, 0, configs.size, numConfigs, 0)

            val contextAttribs = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE)
            eglContext = EGL14.eglCreateContext(
                eglDisplay, configs[0], EGL14.EGL_NO_CONTEXT, contextAttribs, 0
            )
            eglSurface = EGL14.eglCreateWindowSurface(
                eglDisplay, configs[0], outputSurface, intArrayOf(EGL14.EGL_NONE), 0
            )
            EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)

            val textures = IntArray(1)
            GLES20.glGenTextures(1, textures, 0)
            textureId = textures[0]
            GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, textureId)
            GLES20.glTexParameteri(
                GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR
            )
            GLES20.glTexParameteri(
                GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR
            )
            GLES20.glTexParameteri(
                GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE
            )
            GLES20.glTexParameteri(
                GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE
            )

            surfaceTexture = SurfaceTexture(textureId)
            surfaceTexture.setOnFrameAvailableListener(this)

            val quadVertices = floatArrayOf(
                -1f, -1f,
                1f, -1f,
                -1f, 1f,
                1f, 1f
            )
            vertexBuffer = ByteBuffer.allocateDirect(quadVertices.size * 4)
                .order(ByteOrder.nativeOrder())
                .asFloatBuffer()
                .apply {
                    put(quadVertices)
                    position(0)
                }

            program = buildProgram()
            posHandle = GLES20.glGetAttribLocation(program, "aPosition")
            stMatrixHandle = GLES20.glGetUniformLocation(program, "uSTMatrix")
            cropScaleHandle = GLES20.glGetUniformLocation(program, "uCropScale")
            rotationHandle = GLES20.glGetUniformLocation(program, "uRotationQuarter")
            hasColorMatrixHandle = GLES20.glGetUniformLocation(program, "uHasColorMatrix")
            colorRow0Handle = GLES20.glGetUniformLocation(program, "uColorRow0")
            colorRow1Handle = GLES20.glGetUniformLocation(program, "uColorRow1")
            colorRow2Handle = GLES20.glGetUniformLocation(program, "uColorRow2")
            colorOffsetHandle = GLES20.glGetUniformLocation(program, "uColorOffset")
        }

        override fun onFrameAvailable(st: SurfaceTexture?) {
            synchronized(frameSync) {
                frameAvailable = true
                frameSync.notifyAll()
            }
        }

        fun awaitAndDrawFrame(presentationTimeUs: Long) {
            synchronized(frameSync) {
                val deadline = System.currentTimeMillis() + 2500L
                while (!frameAvailable) {
                    val remaining = deadline - System.currentTimeMillis()
                    if (remaining <= 0L) break
                    frameSync.wait(remaining)
                }
                frameAvailable = false
            }

            surfaceTexture.updateTexImage()
            surfaceTexture.getTransformMatrix(stMatrix)

            GLES20.glClearColor(0f, 0f, 0f, 1f)
            GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
            GLES20.glUseProgram(program)
            GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
            GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, textureId)

            GLES20.glEnableVertexAttribArray(posHandle)
            GLES20.glVertexAttribPointer(posHandle, 2, GLES20.GL_FLOAT, false, 0, vertexBuffer)
            GLES20.glUniformMatrix4fv(stMatrixHandle, 1, false, stMatrix, 0)
            GLES20.glUniform2f(cropScaleHandle, cropScaleX, cropScaleY)
            GLES20.glUniform1i(rotationHandle, ((rotationDegrees / 90) % 4 + 4) % 4)

            val m = colorMatrix
            if (m != null && m.size == 20) {
                GLES20.glUniform1i(hasColorMatrixHandle, 1)
                GLES20.glUniform3f(colorRow0Handle, m[0], m[1], m[2])
                GLES20.glUniform3f(colorRow1Handle, m[5], m[6], m[7])
                GLES20.glUniform3f(colorRow2Handle, m[10], m[11], m[12])
                GLES20.glUniform3f(
                    colorOffsetHandle,
                    m[4] / 255.0f,
                    m[9] / 255.0f,
                    m[14] / 255.0f
                )
            } else {
                GLES20.glUniform1i(hasColorMatrixHandle, 0)
            }

            GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
            GLES20.glDisableVertexAttribArray(posHandle)

            EGLExt.eglPresentationTimeANDROID(eglDisplay, eglSurface, presentationTimeUs * 1000L)
            EGL14.eglSwapBuffers(eglDisplay, eglSurface)
        }

        fun release() {
            try {
                surfaceTexture.release()
            } catch (_: Exception) {
            }
            EGL14.eglMakeCurrent(
                eglDisplay, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT
            )
            EGL14.eglDestroySurface(eglDisplay, eglSurface)
            EGL14.eglDestroyContext(eglDisplay, eglContext)
            EGL14.eglTerminate(eglDisplay)
        }

        private fun buildProgram(): Int {
            val vertexShaderSrc = """
                attribute vec4 aPosition;
                uniform mat4 uSTMatrix;
                uniform vec2 uCropScale;
                uniform int uRotationQuarter;
                varying vec2 vTexCoord;
                void main() {
                    gl_Position = aPosition;
                    vec2 uv = aPosition.xy * 0.5 + 0.5;
                    vec2 cropped = (uv - 0.5) * uCropScale + 0.5;
                    vec2 rotated;
                    if (uRotationQuarter == 1) {
                        rotated = vec2(1.0 - cropped.y, cropped.x);
                    } else if (uRotationQuarter == 2) {
                        rotated = vec2(1.0 - cropped.x, 1.0 - cropped.y);
                    } else if (uRotationQuarter == 3) {
                        rotated = vec2(cropped.y, 1.0 - cropped.x);
                    } else {
                        rotated = cropped;
                    }
                    vTexCoord = (uSTMatrix * vec4(rotated, 0.0, 1.0)).xy;
                }
            """.trimIndent()

            val fragmentShaderSrc = """
                #extension GL_OES_EGL_image_external : require
                precision mediump float;
                varying vec2 vTexCoord;
                uniform samplerExternalOES sTexture;
                uniform int uHasColorMatrix;
                uniform vec3 uColorRow0;
                uniform vec3 uColorRow1;
                uniform vec3 uColorRow2;
                uniform vec3 uColorOffset;
                void main() {
                    vec4 texel = texture2D(sTexture, vTexCoord);
                    if (uHasColorMatrix == 1) {
                        vec3 rgb;
                        rgb.r = dot(texel.rgb, uColorRow0) + uColorOffset.r;
                        rgb.g = dot(texel.rgb, uColorRow1) + uColorOffset.g;
                        rgb.b = dot(texel.rgb, uColorRow2) + uColorOffset.b;
                        gl_FragColor = vec4(clamp(rgb, 0.0, 1.0), texel.a);
                    } else {
                        gl_FragColor = texel;
                    }
                }
            """.trimIndent()

            val vs = GLES20.glCreateShader(GLES20.GL_VERTEX_SHADER).also {
                GLES20.glShaderSource(it, vertexShaderSrc)
                GLES20.glCompileShader(it)
            }
            val fs = GLES20.glCreateShader(GLES20.GL_FRAGMENT_SHADER).also {
                GLES20.glShaderSource(it, fragmentShaderSrc)
                GLES20.glCompileShader(it)
            }
            return GLES20.glCreateProgram().also {
                GLES20.glAttachShader(it, vs)
                GLES20.glAttachShader(it, fs)
                GLES20.glLinkProgram(it)
            }
        }
    }
}
