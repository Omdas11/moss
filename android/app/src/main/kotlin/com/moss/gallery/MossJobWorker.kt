package com.moss.gallery

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentUris
import android.content.Context
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import androidx.work.Constraints
import androidx.work.Data
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.face.FaceDetection
import com.google.mlkit.vision.label.ImageLabeling
import com.google.mlkit.vision.label.defaults.ImageLabelerOptions
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.TimeUnit
import org.json.JSONArray
import org.json.JSONObject

/**
 * Scheduled batch jobs (duplicate scan / photo indexing) via
 * WorkManager. Fully offline: MediaStore + ML Kit on device only.
 *
 * Each run processes at most `batchSize` items (0 = all remaining),
 * persists progress in SharedPreferences, and enqueues a follow-up
 * run when work remains, so a whole library is never processed in
 * one burst. Results are written to files in filesDir and imported
 * by Dart on next launch (see MossJobScheduler.consumeResults).
 * Scheduling is inexact: WorkManager may defer for Doze and the
 * charging/idle constraints. No exact-alarm permission is used.
 */
class MossJobWorker(context: Context, params: WorkerParameters) :
    Worker(context, params) {

    override fun doWork(): Result {
        val type = inputData.getString("type") ?: return Result.failure()
        val batchSize = inputData.getInt("batchSize", 250)
        val notify = inputData.getBoolean("notify", true)
        return try {
            val remaining = when (type) {
                "duplicates" -> runDuplicates(batchSize)
                "index" -> runIndex(batchSize)
                else -> 0
            }
            if (remaining > 0) {
                enqueue(
                    applicationContext, type, batchSize,
                    inputData.getBoolean("chargingOnly", false),
                    inputData.getBoolean("idleOnly", false),
                    notify, delayMillis = 60_000,
                )
            } else if (notify) {
                notifyDone(
                    if (type == "index") "Indexing finished"
                    else "Duplicate scan finished",
                    "Open Moss to see the results.",
                )
            }
            Result.success()
        } catch (e: Exception) {
            if (notify) {
                notifyDone(
                    if (type == "index") "Indexing failed"
                    else "Duplicate scan failed",
                    "Open Moss to retry. Progress so far is saved.",
                )
            }
            Result.failure()
        }
    }

    private fun prefs() =
        applicationContext.getSharedPreferences("moss_jobs", Context.MODE_PRIVATE)

    /** Returns how many candidates still remain after this batch. */
    private fun runDuplicates(batchSize: Int): Int {
        val resolver = applicationContext.contentResolver
        val sizes = HashMap<Long, Long>()
        resolver.query(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
            arrayOf(MediaStore.Images.Media._ID, MediaStore.Images.Media.SIZE),
            null, null, null,
        )?.use { c ->
            while (c.moveToNext()) {
                val size = c.getLong(1)
                if (size > 0) sizes[c.getLong(0)] = size
            }
        }
        val counts = sizes.values.groupingBy { it }.eachCount()
        val candidates = sizes.entries
            .filter { (counts[it.value] ?: 0) > 1 }
            .map { it.key }
            .sorted()
        val store = prefs()
        val hashes = JSONObject(store.getString("dup_hashes", "{}") ?: "{}")
        var cursor = store.getInt("dup_cursor", 0)
        if (cursor > candidates.size) cursor = 0
        val limit = if (batchSize <= 0) candidates.size
        else minOf(candidates.size, cursor + batchSize)
        for (i in cursor until limit) {
            val id = candidates[i]
            if (!hashes.has(id.toString())) {
                val uri = ContentUris.withAppendedId(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id,
                )
                hashUri(uri)?.let { hashes.put(id.toString(), it) }
            }
            store.edit()
                .putInt("dup_cursor", i + 1)
                .putString("dup_hashes", hashes.toString())
                .apply()
        }
        val done = limit >= candidates.size
        if (done) {
            val byHash = HashMap<String, MutableList<String>>()
            for (id in hashes.keys()) {
                byHash.getOrPut(hashes.getString(id)) { mutableListOf() }
                    .add(id)
            }
            val groups = JSONArray()
            for (group in byHash.values) {
                if (group.size > 1) groups.put(JSONArray(group.sorted()))
            }
            File(applicationContext.filesDir, "moss_dup_results.json")
                .writeText(groups.toString())
            store.edit().remove("dup_cursor").remove("dup_hashes").apply()
            return 0
        }
        return candidates.size - limit
    }

    private fun hashUri(uri: Uri): String? = try {
        val digest = MessageDigest.getInstance("SHA-256")
        applicationContext.contentResolver.openInputStream(uri)?.use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                digest.update(buffer, 0, n)
            }
        } ?: return null
        digest.digest().joinToString("") { "%02x".format(it) }
    } catch (e: Exception) {
        null
    }

    /** Returns how many images still remain after this batch. */
    private fun runIndex(batchSize: Int): Int {
        val resolver = applicationContext.contentResolver
        val ids = ArrayList<Long>()
        resolver.query(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
            arrayOf(MediaStore.Images.Media._ID),
            null, null, MediaStore.Images.Media._ID + " ASC",
        )?.use { c -> while (c.moveToNext()) ids.add(c.getLong(0)) }
        val store = prefs()
        val doneIds = HashSet(
            store.getStringSet("index_done", emptySet()) ?: emptySet(),
        )
        val pending = ids.filter { it.toString() !in doneIds }
        val batch = if (batchSize <= 0) pending else pending.take(batchSize)
        val ocr = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        val labels = ImageLabeling.getClient(ImageLabelerOptions.DEFAULT_OPTIONS)
        val faces = FaceDetection.getClient()
        val out = File(applicationContext.filesDir, "moss_index_results.jsonl")
        for (id in batch) {
            val uri = ContentUris.withAppendedId(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id,
            )
            val text = indexOne(uri, ocr, labels, faces)
            if (text != null) {
                out.appendText(
                    JSONObject().put("id", id.toString())
                        .put("text", text).toString() + "\n",
                )
            }
            doneIds.add(id.toString())
            store.edit().putStringSet("index_done", doneIds).apply()
        }
        val remaining = pending.size - batch.size
        if (remaining <= 0) {
            // Keep doneIds: re-running a scheduled index then only
            // covers new photos. Dart import clears result file.
            return 0
        }
        return remaining
    }

    private fun indexOne(
        uri: Uri,
        ocr: com.google.mlkit.vision.text.TextRecognizer,
        labels: com.google.mlkit.vision.label.ImageLabeler,
        faces: com.google.mlkit.vision.face.FaceDetector,
    ): String? = try {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        applicationContext.contentResolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, bounds)
        }
        var sample = 1
        while (bounds.outWidth / sample > 1600 ||
            bounds.outHeight / sample > 1600
        ) sample *= 2
        val options = BitmapFactory.Options().apply { inSampleSize = sample }
        val bitmap = applicationContext.contentResolver
            .openInputStream(uri)?.use {
                BitmapFactory.decodeStream(it, null, options)
            } ?: return null
        val image = InputImage.fromBitmap(bitmap, 0)
        val tags = Tasks.await(labels.process(image)).map { it.text }
        val people = Tasks.await(faces.process(image)).size
        val text = Tasks.await(ocr.process(image)).text
        bitmap.recycle()
        (tags + listOf(if (people > 0) "people $people faces" else "", text))
            .joinToString(" ")
    } catch (e: Exception) {
        null
    }

    private fun notifyDone(title: String, body: String) {
        val manager = applicationContext
            .getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    "moss_updates", "Moss updates",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
            )
        }
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(applicationContext, "moss_updates")
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(applicationContext)
        }
        manager.notify(
            6,
            builder.setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setAutoCancel(true)
                .build(),
        )
    }

    companion object {
        /**
         * Lazy, guarded WorkManager initialization. Auto-init via
         * androidx.startup is removed in the manifest: it ran before
         * any app code and could kill the process on open (2.4.1
         * crash). Here a failure only fails the schedule request,
         * which the Dart side reports; the app itself always opens.
         */
        fun ensureInitialized(context: Context) {
            try {
                WorkManager.initialize(
                    context.applicationContext,
                    androidx.work.Configuration.Builder().build(),
                )
            } catch (e: IllegalStateException) {
                // Already initialized (e.g. second schedule call).
            }
        }

        fun enqueue(
            context: Context,
            type: String,
            batchSize: Int,
            chargingOnly: Boolean,
            idleOnly: Boolean,
            notify: Boolean,
            delayMillis: Long,
        ) {
            val constraints = Constraints.Builder()
                .setRequiresCharging(chargingOnly)
                .setRequiresDeviceIdle(idleOnly)
                .build()
            val request = OneTimeWorkRequestBuilder<MossJobWorker>()
                .setConstraints(constraints)
                .setInitialDelay(delayMillis, TimeUnit.MILLISECONDS)
                .setInputData(
                    Data.Builder()
                        .putString("type", type)
                        .putInt("batchSize", batchSize)
                        .putBoolean("chargingOnly", chargingOnly)
                        .putBoolean("idleOnly", idleOnly)
                        .putBoolean("notify", notify)
                        .build(),
                )
                .build()
            ensureInitialized(context)
            WorkManager.getInstance(context).enqueueUniqueWork(
                "moss-job-$type", ExistingWorkPolicy.REPLACE, request,
            )
        }

        fun cancel(context: Context, type: String) {
            ensureInitialized(context)
            WorkManager.getInstance(context)
                .cancelUniqueWork("moss-job-$type")
        }
    }
}
