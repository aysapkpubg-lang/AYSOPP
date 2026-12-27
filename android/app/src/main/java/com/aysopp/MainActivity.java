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
    // أداة تشخيص مؤقتة: تبدأ قبل super حتى تلتقط أعطال الإقلاع وتسجيل الإضافات
    CrashLogger.install(this);
    crashReport = CrashLogger.read(this);
    super.onCreate(savedInstanceState);
    if (crashReport != null) {
      // نعرض التقرير بواجهة أندرويد مباشرة، والفتح التالي يعود طبيعياً
      android.widget.TextView text = new android.widget.TextView(this);
      text.setText(crashReport);
      text.setTextIsSelectable(true);
      text.setTextSize(12);
      text.setTextColor(0xFF000000);
      text.setPadding(32, 96, 32, 96);
      android.widget.ScrollView scroll = new android.widget.ScrollView(this);
      scroll.setBackgroundColor(0xFFFFFFFF);
      scroll.addView(text);
      setContentView(scroll);
      CrashLogger.clear(this);
      return;
    }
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
  private String crashReport;

  @Override
  protected void onStop() {
    if (voice != null) voice.release();
    super.onStop();
  }

  @Override
  public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
    // عند عرض تقرير الإغلاق لا نشغّل الإضافات حتى لا يتكرر العطل
    if (crashReport != null) return;
    super.configureFlutterEngine(flutterEngine);

    // تسجيل الإضافات مباشرة، لأن التسجيل التلقائي قد يفشل بصمت (المكرر يتم تجاهله)
    String pluginError = null;
    try {
      io.flutter.plugins.GeneratedPluginRegistrant.registerWith(flutterEngine);
    } catch (Throwable t) {
      pluginError = android.util.Log.getStackTraceString(t);
    }
    // CodeAssist يعيد توليد GeneratedPluginRegistrant بدون هذه الإضافات الخمس، فنسجلها هنا.
    // المسجلة مسبقاً يتجاهلها المحرك. كل واحدة منفصلة حتى لا يوقف فشلها الباقي.
    try {
      flutterEngine.getPlugins().add(new io.flutter.plugins.firebase.core.FlutterFirebaseCorePlugin());
    } catch (Throwable t) {
      pluginError = android.util.Log.getStackTraceString(t);
    }
    try {
      flutterEngine.getPlugins().add(
          new io.flutter.plugins.flutter_plugin_android_lifecycle.FlutterAndroidLifecyclePlugin());
    } catch (Throwable t) {
      pluginError = android.util.Log.getStackTraceString(t);
    }
    try {
      flutterEngine.getPlugins().add(new dev.fluttercommunity.plus.packageinfo.PackageInfoPlugin());
    } catch (Throwable t) {
      pluginError = android.util.Log.getStackTraceString(t);
    }
    try {
      flutterEngine.getPlugins().add(new io.flutter.plugins.urllauncher.UrlLauncherPlugin());
    } catch (Throwable t) {
      pluginError = android.util.Log.getStackTraceString(t);
    }
    try {
      flutterEngine.getPlugins().add(new io.flutter.plugins.videoplayer.VideoPlayerPlugin());
    } catch (Throwable t) {
      pluginError = android.util.Log.getStackTraceString(t);
    }

    // تشخيص مؤقت: هل سُجلت firebase_core فعلاً؟ (رقم 2 يميّز هذه النسخة عن الأقدم)
    String coreState;
    try {
      coreState = String.valueOf(flutterEngine.getPlugins().has(
          io.flutter.plugins.firebase.core.FlutterFirebaseCorePlugin.class));
    } catch (Throwable t) {
      coreState = t.toString();
    }
    final String pluginReport = "تشخيص 2 - firebase_core: " + coreState
        + (pluginError == null ? "" : "\n" + pluginError);

    // دخول جوجل الخاص بميفو: يمرَّر تطبيق 'mivo' صراحةً حتى لا يذهب الطلب إلى مشروع الدردشات
    new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), "aysopp/mivo_google")
        .setMethodCallHandler((call, result) -> {
          if (!"signIn".equals(call.method)) {
            result.notImplemented();
            return;
          }
          try {
            com.google.firebase.auth.FirebaseAuth auth =
                com.google.firebase.auth.FirebaseAuth.getInstance(
                    com.google.firebase.FirebaseApp.getInstance("mivo"));
            com.google.android.gms.tasks.Task<com.google.firebase.auth.AuthResult> task =
                auth.getPendingAuthResult();
            if (task == null) {
              com.google.firebase.auth.OAuthProvider.Builder provider =
                  com.google.firebase.auth.OAuthProvider.newBuilder("google.com", auth);
              provider.setScopes(java.util.Collections.singletonList("email"));
              provider.addCustomParameter("prompt", "select_account");
              task = auth.startActivityForSignInWithProvider(this, provider.build());
            }
            task.addOnSuccessListener(r -> result.success(true))
                .addOnFailureListener(e -> {
                  String code = "unknown";
                  if (e instanceof com.google.firebase.auth.FirebaseAuthException) {
                    code = ((com.google.firebase.auth.FirebaseAuthException) e).getErrorCode()
                        .replaceFirst("^ERROR_", "")
                        .toLowerCase(java.util.Locale.ROOT)
                        .replace('_', '-');
                  }
                  result.error(code, e.getMessage(), null);
                });
          } catch (Exception e) {
            result.error("unknown", String.valueOf(e.getMessage()), null);
          }
        });

    // قناة الرسائل الصوتية
    voice = new VoiceChannel(this, flutterEngine.getDartExecutor().getBinaryMessenger());

    // قناة ضغط فيديو ميفو قبل الرفع: تُرجع المسار الناتج، وترسل نسبة التقدم كاستدعاء "progress"
    final MethodChannel compressChannel =
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), "aysopp/video_compress");
    final android.os.Handler mainHandler = new android.os.Handler(android.os.Looper.getMainLooper());
    compressChannel.setMethodCallHandler((call, result) -> {
      if (!"compress".equals(call.method)) {
        result.notImplemented();
        return;
      }
      String src = call.argument("path");
      String dst = call.argument("output");
      if (src == null || dst == null) {
        result.error("bad_args", "path or output is missing", null);
        return;
      }
      VideoCompressor.compress(src, dst,
          new VideoCompressor.ChannelCallback(mainHandler, compressChannel, result));
    });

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

    // أداة تشخيص مؤقتة: قراءة تقرير آخر إغلاق ثم مسحه
    new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), "aysopp/crash")
        .setMethodCallHandler((call, result) -> {
          switch (call.method) {
            case "plugins":
              result.success(pluginReport);
              break;
            case "read":
              result.success(CrashLogger.read(this));
              break;
            case "clear":
              CrashLogger.clear(this);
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
