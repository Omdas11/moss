package com.moss.gallery

import android.app.Activity
import android.os.Build
import android.os.CancellationSignal
import android.view.WindowManager
import android.hardware.biometrics.BiometricPrompt

import com.google.crypto.tink.streamingaead.StreamingAeadConfig
import com.google.crypto.tink.streamingaead.StreamingAeadKeyTemplates
import com.google.crypto.tink.integration.android.AndroidKeysetManager
import com.google.crypto.tink.StreamingAead
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import com.google.mlkit.vision.label.ImageLabeling
import com.google.mlkit.vision.label.defaults.ImageLabelerOptions
import com.google.mlkit.vision.face.FaceDetection
import com.google.android.gms.tasks.Tasks
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import net.lingala.zip4j.ZipFile
import net.lingala.zip4j.model.ZipParameters
import net.lingala.zip4j.model.enums.EncryptionMethod
import net.lingala.zip4j.model.enums.CompressionMethod

class MossTools(private val host: Activity, engine: FlutterEngine) {
    private val worker = Executors.newSingleThreadExecutor()
    private val cipher by lazy {
        StreamingAeadConfig.register()
        AndroidKeysetManager.Builder().withSharedPref(host, "media", "moss_keys")
            .withKeyTemplate(StreamingAeadKeyTemplates.AES256_GCM_HKDF_1MB)
            .withMasterKeyUri("android-keystore://moss-v2")
            .build().keysetHandle.getPrimitive(StreamingAead::class.java)
    }
    private val ocr by lazy { TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS) }
    private val labels by lazy { ImageLabeling.getClient(ImageLabelerOptions.DEFAULT_OPTIONS) }
    private val faces by lazy { FaceDetection.getClient() }

    private fun read(f: File, aad: String = f.name) =
        cipher.newDecryptingStream(f.inputStream(), aad.toByteArray())

    private fun encrypt(f: File, aad: String = f.name) =
        cipher.newEncryptingStream(f.outputStream(), aad.toByteArray())

    init {
        MethodChannel(engine.dartExecutor.binaryMessenger,"moss.tools").setMethodCallHandler { call, result ->
            fun arg(key:String) = requireNotNull(call.argument<String>(key))
            if(call.method=="shield"){
                if(call.arguments==true) host.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                else host.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                result.success(null)
            } else if(call.method=="deviceLockAvailable"){
                val km = host.getSystemService(android.app.KeyguardManager::class.java)
                result.success(km?.isDeviceSecure == true)
            } else if(call.method=="auth"){
                if(Build.VERSION.SDK_INT<29) result.success(false)
                else BiometricPrompt.Builder(host).setTitle("Unlock Moss")
                    .setDeviceCredentialAllowed(true).build()
                    .authenticate(CancellationSignal(),host.mainExecutor,object:BiometricPrompt.AuthenticationCallback(){
                        override fun onAuthenticationSucceeded(r:BiometricPrompt.AuthenticationResult){result.success(true)}
                        override fun onAuthenticationError(code:Int,msg:CharSequence){result.success(false)}
                    })
            } else worker.execute {
                try {
                    val f=File(arg("path"))
                    val value:Any?=when(call.method){
                        "seal" -> {
                            val out=File(arg("out"))
                            encrypt(out).use { dst -> f.inputStream().use { it.copyTo(dst) } }
                            read(out).use { src ->
                                val buf=ByteArray(65536)
                                var n=0L
                                while(true){val count=src.read(buf); if(count<0)break; n+=count}
                                check(n==f.length())
                            }
                            null
                        }
                        "open" -> {
                            File(arg("out")).outputStream().use { dst -> read(f).use { it.copyTo(dst) } }
                            null
                        }
                        "write" -> {
                            encrypt(f,"index").use{it.write(arg("text").toByteArray())}
                            null
                        }
                        "read" -> read(f,"index").bufferedReader().use{it.readText()}
                        "backup" -> {
                            val files=requireNotNull(call.argument<List<String>>("files"))
                            ZipFile(f,arg("password").toCharArray()).use { zip ->
                                files.forEachIndexed { i,path ->
                                    val src=File(path)
                                    val params=ZipParameters().apply{
                                        isEncryptFiles=true
                                        encryptionMethod=EncryptionMethod.AES
                                        compressionMethod=CompressionMethod.DEFLATE
                                        fileNameInZip="media/$i"
                                    }
                                    (if(src.extension=="moss")read(src) else src.inputStream()).use{zip.addStream(it,params)}
                                }
                                zip.addStream(arg("metadata").byteInputStream(),ZipParameters().apply{
                                    isEncryptFiles=true
                                    encryptionMethod=EncryptionMethod.AES
                                    fileNameInZip="catalog.json"
                                })
                            }
                            null
                        }
                        "restore" -> {
                            val dir=File(arg("out"))
                            ZipFile(f,arg("password").toCharArray()).use { zip ->
                                val catalog=zip.getFileHeader("catalog.json")
                                require(catalog.isEncrypted && catalog.uncompressedSize in 1..16777216L)
                                val text=zip.getInputStream(catalog).bufferedReader().use{it.readText()}
                                val count=org.json.JSONArray(text).length()
                                require(count<=100000)
                                for(i in 0 until count){
                                    val h=zip.getFileHeader("media/$i")
                                    require(h.isEncrypted && h.uncompressedSize in 1..dir.usableSpace)
                                    encrypt(File(dir,"$i.moss")).use{dst->zip.getInputStream(h).use{it.copyTo(dst)}}
                                }
                                text
                            }
                        }
                        "clip" -> {
                            val ex=android.media.MediaExtractor()
                            val out=android.media.MediaMuxer(arg("out"),android.media.MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
                            try{
                                ex.setDataSource(f.absolutePath)
                                val tracks=mutableMapOf<Int,Int>()
                                val mute=call.argument<Boolean>("mute")==true
                                for(i in 0 until ex.trackCount){
                                    val fmt=ex.getTrackFormat(i)
                                    val mime=fmt.getString("mime")?:""
                                    if(mime.startsWith("video/")||(!mute&&mime.startsWith("audio/"))){
                                        if(fmt.containsKey("rotation-degrees"))out.setOrientationHint(fmt.getInteger("rotation-degrees"))
                                        tracks[i]=out.addTrack(fmt)
                                        ex.selectTrack(i)
                                    }
                                }
                                val start=call.argument<Int>("start")!!*1000000L
                                val end=call.argument<Int>("end")!!*1000000L
                                ex.seekTo(start,android.media.MediaExtractor.SEEK_TO_NEXT_SYNC)
                                val base=ex.sampleTime
                                require(base>=0&&base<end)
                                out.start()
                                val buffer=java.nio.ByteBuffer.allocateDirect(16*1024*1024)
                                val info=android.media.MediaCodec.BufferInfo()
                                while(ex.sampleTime in base until end){
                                    val count=ex.readSampleData(buffer,0)
                                    if(count<0)break
                                    info.set(0,count,ex.sampleTime-base,ex.sampleFlags and 1)
                                    out.writeSampleData(tracks.getValue(ex.sampleTrackIndex),buffer,info)
                                    if(!ex.advance())break
                                }
                                out.stop()
                            }finally{ex.release();out.release()}
                            null
                        }
                        "index" -> {
                            val image=InputImage.fromFilePath(host,android.net.Uri.fromFile(f))
                            val tags=Tasks.await(labels.process(image)).map{it.text}
                            val people=Tasks.await(faces.process(image)).size
                            val text=Tasks.await(ocr.process(image)).text
                            (tags+listOf(if(people>0)"people $people faces" else "",text)).joinToString(" ")
                        }
                        else -> error("Unknown action")
                    }
                    host.runOnUiThread{result.success(value)}
                }catch(e:Exception){host.runOnUiThread{result.error("FAILED","Moss could not complete this operation",null)}}
            }
        }
    }
}
