package com.aysopp;

import android.Manifest;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import androidx.annotation.NonNull;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;
import com.google.firebase.messaging.FirebaseMessaging;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

/** The app's one Activity. Flutter draws all of it; lib/main.dart is the app. */
public class MainActivity extends FlutterActivity {

  // قناة تفتح الروابط في المتصفح الافتراضي للهاتف
  private static final String OPEN_URL_CHANNEL = "aysopp/open_url";

  // قناة الإشعارات: تعطي رمز الجهاز وتطلب إذن الإشعارات
  private static final String FCM_CHANNEL = "aysopp/fcm";
  private static final int NOTIFICATION_PERMISSION_REQUEST = 1001;

  // قناة رقم الإصدار: تقرأ الإصدار من إعدادات التطبيق نفسها (من pubspec.yaml)
  private static final String VERSION_CHANNEL = "aysopp/app_version";

  @Override
  protected void onCreate(Bundle savedInstanceState) {
    super.onCreate(savedInstanceState);
    // قناة الرسائل بأهمية عالية. الاسم الجديد يضمن إنشاء قناة جديدة بالإعدادات الافتراضية المنبثقة،
    // لأن أندرويد لا يغيّر إعدادات قناة موجودة مسبقاً.
    if (Build.VERSION.SDK_INT >= 26) {
      NotificationManager manager = getSystemService(NotificationManager.class);
      manager.deleteNotificationChannel("messages");
      NotificationChannel channel = new NotificationChannel(
          "messages_v2", "الرسائل", NotificationManager.IMPORTANCE_HIGH);
      channel.setDescription("إشعارات الرسائل الجديدة");
      channel.enableVibration(true);
      manager.createNotificationChannel(channel);
    }
  }

  @Override
  public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
    super.configureFlutterEngine(flutterEngine);

    new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), OPEN_URL_CHANNEL)
        .setMethodCallHandler((call, result) -> {
          if (!"open".equals(call.method)) {
            result.notImplemented();
            return;
          }
          String url = call.argument("url");
          if (url == null || url.isEmpty()) {
            result.error("bad_args", "url is missing", null);
            return;
          }
          try {
            Intent intent = new Intent(Intent.ACTION_VIEW, Uri.parse(url));
            intent.addCategory(Intent.CATEGORY_BROWSABLE);
            startActivity(intent);
            result.success(true);
          } catch (ActivityNotFoundException e) {
            result.error("no_app", "no app can open this link", null);
          }
        });

    new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), FCM_CHANNEL)
        .setMethodCallHandler((call, result) -> {
          switch (call.method) {
            case "getToken":
              FirebaseMessaging.getInstance().getToken()
                  .addOnCompleteListener(task -> {
                    if (task.isSuccessful() && task.getResult() != null) {
                      result.success(task.getResult());
                    } else {
                      result.error("token_failed", "could not get FCM token", null);
                    }
                  });
              break;
            case "requestPermission":
              if (Build.VERSION.SDK_INT >= 33
                  && ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                      != PackageManager.PERMISSION_GRANTED) {
                ActivityCompat.requestPermissions(
                    this,
                    new String[] { Manifest.permission.POST_NOTIFICATIONS },
                    NOTIFICATION_PERMISSION_REQUEST);
              }
              result.success(true);
              break;
            default:
              result.notImplemented();
          }
        });

    new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), VERSION_CHANNEL)
        .setMethodCallHandler((call, result) -> {
          if (!"get".equals(call.method)) {
            result.notImplemented();
            return;
          }
          try {
            android.content.pm.PackageInfo info =
                getPackageManager().getPackageInfo(getPackageName(), 0);
            java.util.HashMap<String, String> map = new java.util.HashMap<>();
            map.put("version", info.versionName == null ? "" : info.versionName);
            long code = Build.VERSION.SDK_INT >= 28
                ? info.getLongVersionCode() : info.versionCode;
            map.put("build", String.valueOf(code));
            result.success(map);
          } catch (PackageManager.NameNotFoundException e) {
            result.error("no_info", "package info is missing", null);
          }
        });
  }
}
