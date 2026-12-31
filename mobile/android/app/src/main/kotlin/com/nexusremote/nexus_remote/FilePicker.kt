package com.nexusremote.nexus_remote

import android.app.Activity
import android.content.Intent
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread

class FilePicker(private val activity: Activity) {
    private var request: MethodChannel.Result? = null
    private var destination: ByteArray? = null
    private val limit = 16 * 1024 * 1024

    fun bind(channel: MethodChannel) {
        channel.setMethodCallHandler { call, result ->
            if (request != null) {
                result.error("BUSY", null, null)
                return@setMethodCallHandler
            }
            val save = call.method == "save"
            if (!save && call.method != "pick") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val intent = Intent(if (save) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT)
            intent.addCategory(Intent.CATEGORY_OPENABLE)
            intent.type = if (save) "application/octet-stream" else "*/*"
            if (save) {
                val bytes = call.argument<ByteArray>("bytes")
                if (bytes == null || bytes.size > limit) {
                    result.error("SIZE", null, null)
                    return@setMethodCallHandler
                }
                destination = bytes
                intent.putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
            }
            request = result
            try {
                activity.startActivityForResult(intent, 7015)
            } catch (_: Exception) {
                request = null
                destination = null
                result.error("PICKER", null, null)
            }
        }
    }

    fun receive(resultCode: Int, data: Intent?) {
        val reply = request ?: return
        val bytes = destination
        request = null
        destination = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || uri.scheme != "content") {
            reply.success(null)
            return
        }
        thread(name = "NexusFiles") {
            val resolver = activity.contentResolver
            try {
                if (bytes != null) {
                    requireNotNull(resolver.openOutputStream(uri, "w")).use { it.write(bytes) }
                    activity.runOnUiThread { reply.success(true) }
                } else {
                    val columns = arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
                    val name = resolver.query(uri, columns, null, null, null)?.use {
                        if (!it.moveToFirst()) return@use null
                        val index = it.getColumnIndex(OpenableColumns.SIZE)
                        if (index >= 0 && !it.isNull(index)) require(it.getLong(index) <= limit)
                        it.getString(it.getColumnIndexOrThrow(OpenableColumns.DISPLAY_NAME))
                    } ?: "Transfer.bin"
                    val buffer = ByteArray(65536)
                    val out = ByteArrayOutputStream()
                    requireNotNull(resolver.openInputStream(uri)).use { source ->
                        while (true) {
                            val count = source.read(buffer)
                            if (count == -1) break
                            require(out.size() + count <= limit)
                            out.write(buffer, 0, count)
                        }
                    }
                    val value = mapOf("name" to name, "bytes" to out.toByteArray())
                    activity.runOnUiThread { reply.success(value) }
                }
            } catch (_: Exception) {
                activity.runOnUiThread { reply.error("FILE", null, null) }
            }
        }
    }
}
