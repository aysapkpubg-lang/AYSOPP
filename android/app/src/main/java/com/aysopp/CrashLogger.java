package com.aysopp;

import android.content.Context;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.PrintWriter;
import java.io.StringWriter;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/**
 * أداة مؤقتة لتشخيص الإغلاقات: تحفظ تفاصيل آخر خطأ يُغلق التطبيق في ملف،
 * ثم تعرضه في التشغيل التالي. احذف هذا الملف وقناة aysopp/crash بعد حل المشكلة.
 */
public final class CrashLogger {
  private static final String FILE_NAME = "last_crash.txt";

  public static void install(Context context) {
    final Context appContext = context.getApplicationContext();
    final Thread.UncaughtExceptionHandler previous = Thread.getDefaultUncaughtExceptionHandler();
    Thread.setDefaultUncaughtExceptionHandler((thread, throwable) -> {
      try {
        StringWriter sw = new StringWriter();
        throwable.printStackTrace(new PrintWriter(sw));
        String time = new SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(new Date());
        String report = "time: " + time + "\nthread: " + thread.getName() + "\n\n" + sw;
        try (FileOutputStream out = appContext.openFileOutput(FILE_NAME, Context.MODE_PRIVATE)) {
          out.write(report.getBytes(StandardCharsets.UTF_8));
        }
      } catch (Exception ignored) {
        // لا نريد أن يسبب المسجّل خطأً جديداً
      }
      if (previous != null) {
        previous.uncaughtException(thread, throwable);
      }
    });
  }

  public static String read(Context context) {
    File file = new File(context.getFilesDir(), FILE_NAME);
    if (!file.exists()) return null;
    try (FileInputStream in = new FileInputStream(file)) {
      byte[] data = new byte[(int) file.length()];
      int read = in.read(data);
      return new String(data, 0, Math.max(read, 0), StandardCharsets.UTF_8);
    } catch (Exception e) {
      return null;
    }
  }

  public static void clear(Context context) {
    new File(context.getFilesDir(), FILE_NAME).delete();
  }
}
