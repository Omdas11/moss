package com.moss.gallery

import android.content.ContentResolver
import android.provider.MediaStore
import io.flutter.plugin.common.MethodCall
import java.util.Calendar

// Runs on moss.storage's serial background queue. The default timeline sends
// only day counts and page fingerprints across the channel, never all IDs.
internal fun timeline(resolver: ContentResolver, call: MethodCall): Map<String, Any> {
    val sort = call.argument<String>("sort")
    val chip = call.argument<String>("chip")
    val ids = call.argument<List<String>>("only")?.toHashSet()
    val folders = call.argument<List<String>>("folders")
    val minBytes = call.argument<Number>("minBytes")
    val pageSize = requireNotNull(call.argument<Int>("pageSize"))
    val args = mutableListOf<String>()
    val where = mutableListOf(
        "((media_type = 1 AND width > 0 AND height > 0) OR " +
            "(media_type = 3 AND duration >= 0 AND duration <= 86400000 AND width >= 0 AND height >= 0))"
    )
    for ((key, condition) in listOf("from" to "date_added >= ?", "until" to "date_added < ?", "minBytes" to "_size >= ?")) {
        call.argument<Number>(key)?.let { where.add(condition); args.add(it.toString()) }
    }
    when (chip) {
        "photos" -> where.add("media_type = 1")
        "videos" -> where.add("media_type = 3")
        "screenshots" -> where.add("(_display_name LIKE '%screenshot%' OR bucket_display_name LIKE '%screenshot%')")
    }
    if (folders != null) {
        if (folders.isEmpty()) {
            where.add("1 = 0")
        } else {
            where.add("bucket_display_name IN (${folders.joinToString(",") { "?" }})")
            args.addAll(folders)
        }
    }
    val order = when (sort) {
        "sizeLarge" -> "_size DESC, _id DESC"
        "name" -> "_display_name ASC, _id ASC"
        "folder" -> "bucket_display_name ASC, _id ASC"
        "dateOld" -> "date_added ASC"
        else -> "date_added DESC"
    }
    val chronological = sort == "dateNew" || sort == "dateOld"
    val ordered = if (!chronological || ids != null || minBytes != null || chip == "screenshots" || folders != null) ArrayList<String>() else null
    val days = linkedMapOf<String,Int>()
    val hashes = ArrayList<Long>()
    val memories = ArrayList<String>()
    val today = Calendar.getInstance()
    val date = Calendar.getInstance()
    var dayStart = Long.MAX_VALUE
    var dayEnd = Long.MIN_VALUE
    var dayKey = ""
    var anniversary = false
    var count = 0
    var videos = 0
    val cursor = resolver.query(MediaStore.Files.getContentUri("external"),
        arrayOf("_id","date_added","media_type","date_modified"),
        where.joinToString(" AND "), args.toTypedArray(), order) ?: error("MediaStore unavailable")
    cursor.use {
        while (it.moveToNext()) {
            val id = it.getLong(0)
            if (ids != null && id.toString() !in ids) continue
            val seconds = it.getLong(1)
            // Calendar conversion is expensive. Cache local midnight bounds
            // for the current day, including short and long DST days.
            if (seconds < dayStart || seconds >= dayEnd) {
                date.timeInMillis = seconds * 1000L
                val year = date.get(Calendar.YEAR)
                val month = date.get(Calendar.MONTH)
                val day = date.get(Calendar.DAY_OF_MONTH)
                dayKey = (year * 10000 + (month + 1) * 100 + day).toString()
                anniversary = year < today.get(Calendar.YEAR) &&
                    month == today.get(Calendar.MONTH) && day == today.get(Calendar.DAY_OF_MONTH)
                date.clear()
                date.set(year, month, day)
                dayStart = date.timeInMillis / 1000L
                date.clear()
                date.set(year, month, day + 1)
                dayEnd = date.timeInMillis / 1000L
            }
            if (chronological) days[dayKey] = (days[dayKey] ?: 0) + 1
            if (anniversary) memories.add(id.toString())
            ordered?.add(id.toString())
            if (it.getInt(2) == 3) videos++
            if (count % pageSize == 0) hashes.add(17L)
            hashes[hashes.lastIndex] = ((hashes.last() * 31 + id) * 31 + seconds) * 31 + it.getLong(3)
            count++
        }
    }
    val result = mutableMapOf<String,Any>("days" to days, "hashes" to hashes,
        "memories" to memories, "count" to count, "videos" to videos)
    if (ordered != null) result["ordered"] = ordered
    return result
}
