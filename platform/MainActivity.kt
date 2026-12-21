package com.kirtagapps.maassayaci2
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private var updates: PlayUpdates? = null
    override fun onResume() {
        super.onResume()
        updates?.resume()
    }
    override fun onPause() {
        updates?.pause()
        super.onPause()
    }
    override fun onDestroy() {
        updates?.destroy()
        super.onDestroy()
    }

    private var pending:MethodChannel.Result?=null
    private var payload:String?=null
    override fun configureFlutterEngine(engine:FlutterEngine){
        super.configureFlutterEngine(engine)
        updates = PlayUpdates(this, engine.dartExecutor.binaryMessenger)
        MethodChannel(engine.dartExecutor.binaryMessenger,"salary/local").setMethodCallHandler { call,result ->
            if(pending!=null){result.error("busy",null,null);return@setMethodCallHandler}
            try {
                when(call.method){
                    "read","write" -> {
                        pending=result
                        payload=call.arguments as? String
                        val intent=if(payload!=null)Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            type="application/octet-stream"
                            putExtra(Intent.EXTRA_TITLE,"Maas-${System.currentTimeMillis()}.msb")
                        } else Intent(Intent.ACTION_OPEN_DOCUMENT).apply {type="*/*"}
                        intent.addCategory(Intent.CATEGORY_OPENABLE)
                        intent.putExtra(Intent.EXTRA_LOCAL_ONLY,true)
                        startActivityForResult(intent,901)
                    }
                    "permit" -> {
                        if(Build.VERSION.SDK_INT>=33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS")!=PackageManager.PERMISSION_GRANTED){
                            pending=result
                            requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"),902)
                        }else result.success(getSystemService(NotificationManager::class.java).areNotificationsEnabled())
                    }
                    "dates" -> {
                        getSharedPreferences("reminders",0).edit().putStringSet("days",(call.arguments as List<*>).map{it.toString()}.toSet()).apply()
                        Reminder.plan(this)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }catch(e:Exception){pending=null;payload=null;result.error("local",null,null)}
        }
    }
    override fun onRequestPermissionsResult(code:Int,permissions:Array<out String>,results:IntArray){
        super.onRequestPermissionsResult(code,permissions,results)
        if(code==902){pending?.success(results.firstOrNull()==PackageManager.PERMISSION_GRANTED);pending=null}
    }
    @Deprecated("Android document picker")
    override fun onActivityResult(request:Int,code:Int,data:Intent?){
        super.onActivityResult(request,code,data)
        if(request!=901)return
        val reply=pending?:return
        val bytes=payload
        pending=null;payload=null
        val uri=data?.data
        if(code!=RESULT_OK||uri==null){reply.success(null);return}
        if(uri.scheme!="content"){reply.error("uri",null,null);return}
        Thread{
            try{
                val value=if(bytes!=null){
                    requireNotNull(contentResolver.openOutputStream(uri,"wt")).use{it.write(bytes.toByteArray())}
                    "ok"
                }else requireNotNull(contentResolver.openInputStream(uri)).use{
                    val buf=ByteArray(8192)
                    val output=java.io.ByteArrayOutputStream()
                    while(true){val n=it.read(buf);if(n<0)break;require(output.size()+n<=4000000);output.write(buf,0,n)}
                    output.toString("UTF-8")
                }
                runOnUiThread{reply.success(value)}
            }catch(e:Exception){runOnUiThread{reply.error("file",null,null)}}
        }.start()
    }
}

class Reminder:BroadcastReceiver(){
    companion object{
        fun plan(c:Context){
            val prefs=c.getSharedPreferences("reminders",0)
            val dates=prefs.getStringSet("days",emptySet()).orEmpty()
            val next=dates.mapNotNull{it.toLongOrNull()}.filter{it>System.currentTimeMillis()}.minOrNull()
            val manager=c.getSystemService(AlarmManager::class.java)
            val action=PendingIntent.getBroadcast(c,33,Intent(c,Reminder::class.java).setAction("salary.DUE"),PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            manager.cancel(action)
            if(next!=null)manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,next,action)
        }
    }
    override fun onReceive(c:Context,intent:Intent){
        val nm=c.getSystemService(NotificationManager::class.java)
        if(intent.action=="salary.DUE" && nm.areNotificationsEnabled() && c.getSharedPreferences("reminders",0).getStringSet("days",emptySet()).orEmpty().any{System.currentTimeMillis()-(it.toLongOrNull()?:0L) in 0L..86399999L}){
            if(Build.VERSION.SDK_INT>=26)nm.createNotificationChannel(NotificationChannel("payments","Ödeme hatırlatmaları",NotificationManager.IMPORTANCE_DEFAULT))
            val builder=if(Build.VERSION.SDK_INT>=26) Notification.Builder(c,"payments") else Notification.Builder(c)
            val open=PendingIntent.getActivity(c,0,Intent(c,MainActivity::class.java),PendingIntent.FLAG_IMMUTABLE)
            if(Build.VERSION.SDK_INT<33||c.checkSelfPermission("android.permission.POST_NOTIFICATIONS")==PackageManager.PERMISSION_GRANTED)
              nm.notify(77,builder.setSmallIcon(android.R.drawable.ic_popup_reminder).setVisibility(Notification.VISIBILITY_PRIVATE).setContentTitle("Maaş Asistanı").setContentText("Yaklaşan ödemelerinizi kontrol edin.").setContentIntent(open).setAutoCancel(true).build())
        }
        plan(c)
    }
}
