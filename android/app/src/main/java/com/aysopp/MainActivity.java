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

  // قناة المشاركة: نص أو رابط أرسله المستخدم من تطبيق آخر
  private static final String SHARE_CHANNEL = "aysopp/share";
  private String pendingShare;
  private MethodChannel shareChannel;

  // يقرأ النص من نية المشاركة (ACTION_SEND بنوع text/plain)
  private static String readSharedText(Intent intent) {
    if (intent == null || !Intent.ACTION_SEND.equals(intent.getAction())) return null;
    if (!"text/plain".equals(intent.getType())) return null;
    CharSequence text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT);
    return text == null ? null : text.toString();
  }

  // بصمة شهادة توقيع التطبيق المثبّت كما يراها النظام (SHA-1 و SHA-256)
  private static String toHex(byte[] bytes) {
    StringBuilder sb = new StringBuilder();
    for (int i = 0; i < bytes.length; i++) {
      if (i > 0) sb.append(':');
      sb.append(String.format("%02X", bytes[i] & 0xFF));
    }
    return sb.toString();
  }

  private java.util.HashMap<String, Object> readSigningFingerprints() throws Exception {
    PackageManager pm = getPackageManager();
    android.content.pm.Signature[] signatures;
    if (Build.VERSION.SDK_INT >= 28) {
      android.content.pm.PackageInfo info =
          pm.getPackageInfo(getPackageName(), PackageManager.GET_SIGNING_CERTIFICATES);
      signatures = info.signingInfo == null ? null : info.signingInfo.getApkContentsSigners();
    } else {
      android.content.pm.PackageInfo info =
          pm.getPackageInfo(getPackageName(), PackageManager.GET_SIGNATURES);
      signatures = info.signatures;
    }
    java.util.ArrayList<String> sha1 = new java.util.ArrayList<>();
    java.util.ArrayList<String> sha256 = new java.util.ArrayList<>();
    if (signatures != null) {
      for (android.content.pm.Signature s : signatures) {
        byte[] cert = s.toByteArray();
        sha1.add(toHex(java.security.MessageDigest.getInstance("SHA-1").digest(cert)));
        sha256.add(toHex(java.security.MessageDigest.getInstance("SHA-256").digest(cert)));
      }
    }
    java.util.HashMap<String, Object> map = new java.util.HashMap<>();
    map.put("package", getPackageName());
    map.put("sha1", sha1);
    map.put("sha256", sha256);
    return map;
  }

  @Override
  protected void onNewIntent(Intent intent) {
    super.onNewIntent(intent);
    setIntent(intent);
    String text = readSharedText(intent);
    if (text == null) return;
    if (shareChannel != null) {
      shareChannel.invokeMethod("onShare", text);
    } else {
      pendingShare = text;
    }
  }

  @Override
  protected void onCreate(Bundle savedInstanceState) {
    super.onCreate(savedInstanceState);
    // نقرأ المشاركة فقط عند الفتح الأول، لا عند إعادة إنشاء النشاط حتى لا تتكرر
    if (savedInstanceState == null) {
      pendingShare = readSharedText(getIntent());
    }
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

  private VoiceChannel voice;

  @Override
  protected void onStop() {
    if (voice != null) voice.release();
    super.onStop();
  }

  @Override
  public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
    super.configureFlutterEngine(flutterEngine);

    // قناة الرسائل الصوتية
    voice = new VoiceChannel(this, flutterEngine.getDartExecutor().getBinaryMessenger());

    shareChannel = new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), SHARE_CHANNEL);
    shareChannel.setMethodCallHandler((call, result) -> {
      if (!"getPendingShare".equals(call.method)) {
        result.notImplemented();
        return;
      }
      String text = pendingShare;
      pendingShare = null;
      result.success(text);
    });

    // قناة أصوات المحادثة: التشغيل وإعداد تفعيلها
    ChatSoundPlayer sounds = new ChatSoundPlayer(this);
    new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), "aysopp/sounds")
        .setMethodCallHandler((call, result) -> {
          switch (call.method) {
            case "play":
              sounds.play("receive".equals(call.argument("kind")));
              result.success(true);
              break;
            case "isEnabled":
              result.success(sounds.isEnabled());
              break;
            case "setEnabled":
              sounds.setEnabled(Boolean.TRUE.equals(call.argument("value")));
              result.success(true);
              break;
            default:
              result.notImplemented();
          }
        });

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

    // قناة بصمة التوقيع: تُظهر SHA-1 و SHA-256 للنسخة المثبتة
    new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), "aysopp/signature")
        .setMethodCallHandler((call, result) -> {
          if (!"get".equals(call.method)) {
            result.notImplemented();
            return;
          }
          try {
            result.success(readSigningFingerprints());
          } catch (Exception e) {
            result.error("no_signature", String.valueOf(e.getMessage()), null);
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
