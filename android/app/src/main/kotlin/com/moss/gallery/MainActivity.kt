package com.moss.gallery

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.provider.MediaStore
import io.flutter.plugin.common.StandardMethodCodec
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingPermissionResult: MethodChannel.Result? = null

    private var recorder: android.media.MediaRecorder? = null
    private var player: android.media.MediaPlayer? = null
    private var pendingMic: MethodChannel.Result? = null
    private fun stopAudio(){
        recorder?.let { runCatching { it.stop() };it.release() }
        recorder=null
        player?.release()
        player=null
    }
    override fun onPause(){
        stopAudio()
        super.onPause()
    }
    private fun registerVoice(engine: FlutterEngine){
        MethodChannel(engine.dartExecutor.binaryMessenger,"moss.voice").setMethodCallHandler { call, result ->
            try {
                stopAudio()
                if(call.method=="permission"){
                    if(checkSelfPermission(Manifest.permission.RECORD_AUDIO)==PackageManager.PERMISSION_GRANTED){
                        result.success(true)
                    }else{
                        pendingMic=result
                        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO),1002)
                    }
                }else{
                    val id=call.arguments as? String
                    if(id!=null){
                        require(id.matches(Regex("[0-9]+")))
                        val path=java.io.File(filesDir,"note-$id.m4a").absolutePath
                        when(call.method){
                            "record" -> {
                                recorder=android.media.MediaRecorder()
                                recorder!!.apply{
                                    setAudioSource(android.media.MediaRecorder.AudioSource.MIC)
                                    setOutputFormat(android.media.MediaRecorder.OutputFormat.MPEG_4)
                                    setAudioEncoder(android.media.MediaRecorder.AudioEncoder.AAC)
                                    setOutputFile(path)
                                    prepare()
                                    start()
                                }
                            }
                            "play" -> {
                                player=android.media.MediaPlayer()
                                player!!.apply{setDataSource(path);prepare();start()}
                            }
                            "remove" -> java.io.File(path).delete()
                        }
                    }
                    result.success(null)
                }
            }catch(e:Exception){ stopAudio();result.error("VOICE","Could not use audio",null) }
        }
    }
    companion object {
        private const val NOTIFICATION_PERMISSION_CODE = 1001
        private const val CHANNEL_ID = "moss_updates"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        cacheDir.listFiles()?.filter { it.name.startsWith("moss-preview-") }?.forEach { it.delete() }
        MossTools(this, flutterEngine)
        registerVoice(flutterEngine)
        // Query and encode the result on a serial background task queue.
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(
            messenger, "moss.storage", StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        ).setMethodCallHandler { call, result ->
            if (call.method == "folders") {
                try {
                    val folders = linkedMapOf<String,String>()
                    val pathColumn = if (Build.VERSION.SDK_INT >= 29) "relative_path" else "bucket_display_name"
                    contentResolver.query(MediaStore.Files.getContentUri("external"),
                        arrayOf(pathColumn), "media_type IN (1,3)", null, null)?.use {
                        while (it.moveToNext()) {
                            val path = it.getString(0)?.trimEnd('/') ?: continue
                            folders[path.substringAfterLast('/')] = "$path/"
                        }
                    }
                    result.success(folders)
                } catch (_: Exception) {
                    result.error("UNAVAILABLE", "Cannot read folders", null)
                }
            } else if (call.method == "timeline") {
                try { result.success(timeline(contentResolver, call)) }
                catch (_: Exception) { result.error("UNAVAILABLE", "Cannot read timeline", null) }
            } else if (call.method == "getMediaSizes") {
                try {
                    val sizes = HashMap<String, Long>()
                    val cursor = contentResolver.query(
                        MediaStore.Files.getContentUri("external"),
                        arrayOf(android.provider.BaseColumns._ID, MediaStore.MediaColumns.SIZE),
                        "${MediaStore.Files.FileColumns.MEDIA_TYPE} IN (?,?)",
                        arrayOf(
                            MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE.toString(),
                            MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO.toString()
                        ), null
                    ) ?: error("MediaStore unavailable")
                    cursor.use {
                        while (it.moveToNext()) {
                            if (!it.isNull(1)) {
                                val bytes = it.getLong(1)
                                if (bytes >= 0) sizes[it.getString(0)] = bytes
                            }
                        }
                    }
                    result.success(sizes)
                } catch (_: Exception) {
                    result.error("UNAVAILABLE", "Could not read media sizes", null)
                }
            } else if (call.method == "getFreeSpace") {
                try {
                    val stat = StatFs(Environment.getExternalStorageDirectory().path)
                    result.success(stat.availableBytes)
                } catch (e: Exception) {
                    result.error("UNAVAILABLE", "Could not read free space", null)
                }
            } else {
                result.notImplemented()
            }
        }
        // Scheduled batch jobs (WorkManager, inexact by design) and
        // background result import. Fully offline.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "moss.jobs",
        ).setMethodCallHandler { call, result ->
            // A job-scheduling failure must never crash the app
            // (2.4.1 crash-on-open): report it to Dart instead.
            try {
            when (call.method) {
                "schedule" -> {
                    val type = call.argument<String>("type") ?: ""
                    val at = call.argument<Number>("atMillis")?.toLong() ?: 0L
                    MossJobWorker.enqueue(
                        this, type,
                        call.argument<Int>("batchSize") ?: 250,
                        call.argument<Boolean>("chargingOnly") == true,
                        call.argument<Boolean>("idleOnly") == true,
                        call.argument<Boolean>("notify") != false,
                        (at - System.currentTimeMillis()).coerceAtLeast(0L),
                    )
                    result.success(true)
                }
                "cancel" -> {
                    MossJobWorker.cancel(
                        this, call.argument<String>("type") ?: "",
                    )
                    result.success(null)
                }
                "consumeResults" -> {
                    val out = HashMap<String, Any>()
                    val indexFile = java.io.File(filesDir, "moss_index_results.jsonl")
                    if (indexFile.exists()) {
                        val index = HashMap<String, String>()
                        indexFile.readLines().forEach { line ->
                            if (line.isNotBlank()) {
                                val obj = org.json.JSONObject(line)
                                index[obj.getString("id")] = obj.getString("text")
                            }
                        }
                        if (index.isNotEmpty()) out["index"] = index
                        indexFile.delete()
                    }
                    val dupFile = java.io.File(filesDir, "moss_dup_results.json")
                    if (dupFile.exists()) {
                        val groups = org.json.JSONArray(dupFile.readText())
                        val list = ArrayList<List<String>>()
                        for (i in 0 until groups.length()) {
                            val group = groups.getJSONArray(i)
                            list.add(List(group.length()) { group.getString(it) })
                        }
                        if (list.isNotEmpty()) out["duplicates"] = list
                        dupFile.delete()
                    }
                    result.success(out)
                }
                else -> result.notImplemented()
            }
            } catch (t: Throwable) {
                result.error("moss_jobs_failed", t.message, null)
            }
        }
        // Local notifications only: completion/failure events, no server.
        // Framework APIs only (NotificationManager) — no extra dependency.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "moss.notifications",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "showNotification" -> {
                    val id = call.argument<Int>("id") ?: 0
                    val title = call.argument<String>("title") ?: "Moss"
                    val body = call.argument<String>("body") ?: ""
                    showNotification(id, title, body)
                    result.success(null)
                }
                "requestNotificationPermission" -> {
                    requestNotificationPermission(result)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun showNotification(id: Int, title: String, body: String) {
        val manager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Moss updates",
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                description =
                    "Finished exports and scans, and photo library problems."
            }
            manager.createNotificationChannel(channel)
        }
        val intent = Intent(this, MainActivity::class.java)
        val pending = PendingIntent.getActivity(
            this,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val notification = builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setContentIntent(pending)
            .setAutoCancel(true)
            .build()
        manager.notify(id, notification)
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            // Android 12 and older: notifications are on by default.
            result.success(true)
            return
        }
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        // Ask once; the answer comes back in onRequestPermissionsResult.
        pendingPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            NOTIFICATION_PERMISSION_CODE,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if(requestCode==1002){
            pendingMic?.success(grantResults.firstOrNull()==PackageManager.PERMISSION_GRANTED)
            pendingMic=null
        }
        if (requestCode == NOTIFICATION_PERMISSION_CODE) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }
}
