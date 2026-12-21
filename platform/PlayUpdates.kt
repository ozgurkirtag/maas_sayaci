package com.kirtagapps.maassayaci2

import android.app.Activity
import android.app.AlertDialog
import com.google.android.play.core.appupdate.AppUpdateInfo
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

// Main-thread, activity-scoped. No storage, account, permissions or server.
class PlayUpdates(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "kirtag/play-updates")
    private val manager by lazy { AppUpdateManagerFactory.create(activity) }
    private var info: AppUpdateInfo? = null
    private var pending: MethodChannel.Result? = null
    private var foreground = false
    private var closed = false
    private var tr = false
    private var ready = false
    private var retry = false
    private var dialog: AlertDialog? = null
    private var listening = false
    private val listener = InstallStateUpdatedListener { state ->
        if (pending != null) status(state.installStatus())
    }

    init {
        channel.setMethodCallHandler { call, reply ->
            if (closed || pending != null) {
                reply.success(null)
                return@setMethodCallHandler
            }
            pending = reply
            runCatching {
                when (call.method) {
                    "check" -> query(false)
                    "immediate", "flexible", "pending" -> {
                        tr = call.arguments == true
                        launch(call.method)
                    }
                    else -> finish()
                }
            }.onFailure { finish() }
        }
    }

    private fun query(again: Boolean) {
        val request = pending
        manager.appUpdateInfo.addOnCompleteListener { task ->
            if (closed || pending !== request) return@addOnCompleteListener
            runCatching {
                val i = task.result
                info = i
                val resume = i.updateAvailability() == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS
                val available = i.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE
                val active = i.installStatus() in listOf(InstallStatus.PENDING, InstallStatus.DOWNLOADING,
                    InstallStatus.DOWNLOADED, InstallStatus.INSTALLING)
                val immediate = (available || resume) && i.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE)
                if (again) {
                    if (immediate) launch("immediate") else finish()
                } else {
                    finish(mapOf("resume" to resume, "pending" to active, "priority" to i.updatePriority(),
                        "immediate" to immediate, "flexible" to (available && i.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE))))
                }
            }.onFailure { finish() }
        }
    }

    private fun launch(mode: String) {
        val i = info ?: return finish()
        info = null
        if (!foreground || activity.isFinishing) return finish()
        val urgent = mode == "immediate"
        if (!urgent) {
            listening = true
            manager.registerListener(listener)
        }
        if (mode == "pending") return status(i.installStatus())
        val type = if (urgent) AppUpdateType.IMMEDIATE else AppUpdateType.FLEXIBLE
        val options = AppUpdateOptions.newBuilder(type).build()
        manager.startUpdateFlow(i, activity, options).addOnCompleteListener { task ->
            if (closed || pending == null) return@addOnCompleteListener
            if (!task.isSuccessful) finish()
            else if (urgent && task.result == Activity.RESULT_CANCELED) {
                retry = true
                prompt()
            } else if (task.result != Activity.RESULT_OK) finish()
            // Accepted: keep ads off until install, cancellation or failure.
        }
    }

    private fun status(value: Int) {
        when (value) {
            InstallStatus.DOWNLOADED -> { ready = true; prompt() }
            InstallStatus.FAILED, InstallStatus.CANCELED, InstallStatus.INSTALLED -> finish()
        }
    }

    fun resume() { foreground = true; prompt() }
    fun pause() { foreground = false }

    private fun prompt() {
        if (closed || !foreground || dialog != null || (!ready && !retry) || activity.isFinishing) return
        runCatching {
            val required = retry
            ready = false
            retry = false
            fun label(a: String, b: String) = if (tr) a else b
            dialog = AlertDialog.Builder(activity)
                .setMessage(if (required) label("Devam etmek için güncelleyin.", "Update to continue.")
                    else label("Güncelleme hazır. Şimdi yeniden başlatılsın mı?", "Update ready. Restart now?"))
                .setCancelable(!required)
                .setOnCancelListener { finish() }
                .setPositiveButton(if (required) label("Tekrar dene","Retry") else label("Yeniden başlat","Restart")) { _, _ ->
                    dialog = null
                    runCatching {
                        if (required) query(true)
                        else manager.completeUpdate().addOnFailureListener { finish() }
                    }.onFailure { finish() }
                }
                .setNegativeButton(if (required) label("Çık","Exit") else label("Sonra","Later")) { _, _ ->
                    if (required) activity.finish() else finish()
                }.show()
        }.onFailure { finish() }
    }

    private fun finish(value: Any? = null) {
        if (listening) runCatching { manager.unregisterListener(listener) }
        listening = false
        ready = false
        retry = false
        dialog?.dismiss()
        dialog = null
        val reply = pending
        pending = null
        reply?.success(value)
    }

    fun destroy() {
        closed = true
        channel.setMethodCallHandler(null)
        pending = null
        finish()
    }
}
