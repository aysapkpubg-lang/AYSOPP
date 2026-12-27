package com.aysopp;

import android.media.MediaMetadataRetriever;
import android.os.Handler;
import com.otaliastudios.transcoder.Transcoder;
import com.otaliastudios.transcoder.TranscoderListener;
import com.otaliastudios.transcoder.strategy.DefaultVideoStrategy;
import io.flutter.plugin.common.MethodChannel;

/**
 * ضغط فيديوهات ميفو قبل الرفع: يخفض الفيديو إلى 720 في الضلع الأقصر،
 * مع الحفاظ على نسبة العرض إلى الارتفاع. إذا كان الفيديو بجودة 720 أو أقل
 * يُعاد المسار الأصلي دون إعادة ترميز.
 *
 * ملاحظة: لا تستخدم هذه الفئة أي كلاس داخلي مجهول (anonymous)، لأن CodeAssist
 * يولّد لها مُنشئاً لا يطابق الاستدعاء عند التشغيل فيسقط التطبيق.
 */
final class VideoCompressor {

  /** الضلع الأقصر المطلوب: 720 يعني جودة 720p (أفقياً أو عمودياً). */
  static final int TARGET_SHORT_SIDE = 720;

  interface Callback {
    void onProgress(double fraction);
    void onDone(String path);
    void onError(Throwable error);
  }

  /** ينقل النتائج إلى خيط الواجهة، ويرسلها إلى Dart عبر القناة. */
  static final class ChannelCallback implements Callback {
    private final Handler main;
    private final MethodChannel channel;
    private final MethodChannel.Result result;

    ChannelCallback(Handler main, MethodChannel channel, MethodChannel.Result result) {
      this.main = main;
      this.channel = channel;
      this.result = result;
    }

    @Override
    public void onProgress(double fraction) {
      main.post(() -> channel.invokeMethod("progress", fraction));
    }

    @Override
    public void onDone(String path) {
      main.post(() -> result.success(path));
    }

    @Override
    public void onError(Throwable error) {
      main.post(() -> result.error("compress_failed", String.valueOf(error.getMessage()), null));
    }
  }

  /** يستقبل أحداث المحوّل ويمررها إلى الـ callback. */
  static final class Listener implements TranscoderListener {
    private final Callback callback;
    private final String dst;

    Listener(Callback callback, String dst) {
      this.callback = callback;
      this.dst = dst;
    }

    @Override
    public void onTranscodeProgress(double progress) {
      callback.onProgress(progress);
    }

    @Override
    public void onTranscodeCompleted(int successCode) {
      callback.onDone(dst);
    }

    @Override
    public void onTranscodeCanceled() {
      callback.onError(new Exception("تم إلغاء ضغط الفيديو"));
    }

    @Override
    public void onTranscodeFailed(Throwable exception) {
      callback.onError(exception);
    }
  }

  private VideoCompressor() {}

  /** يبدأ الضغط في خلفية، وينادي الـ callback من خيط المحوّل (لا من خيط الواجهة). */
  static void compress(final String src, final String dst, final Callback cb) {
    new Thread(() -> run(src, dst, cb)).start();
  }

  private static void run(String src, String dst, Callback cb) {
    try {
      double scale = scaleFor(src);
      if (scale >= 1.0) {
        cb.onDone(src);
        return;
      }
      Transcoder.into(dst)
          .addDataSource(src)
          .setVideoTrackStrategy(DefaultVideoStrategy.fraction((float) scale).build())
          .setListener(new Listener(cb, dst))
          .transcode();
    } catch (Throwable t) {
      cb.onError(t);
    }
  }

  /** نسبة التصغير المطلوبة: 1.0 تعني لا تصغير. */
  static double scaleFor(String src) {
    MediaMetadataRetriever r = new MediaMetadataRetriever();
    try {
      r.setDataSource(src);
      int w = parse(r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH));
      int h = parse(r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT));
      if (w <= 0 || h <= 0) return 1.0;
      int shortSide = Math.min(w, h);
      if (shortSide <= TARGET_SHORT_SIDE) return 1.0;
      return (double) TARGET_SHORT_SIDE / shortSide;
    } catch (RuntimeException e) {
      // إذا تعذّرت القراءة يُرفع الملف كما هو، ولا يفشل النشر
      return 1.0;
    } finally {
      try {
        r.release();
      } catch (java.io.IOException e) {
        // لا يؤثر تحرير المستخرج على نتيجة الضغط
      }
    }
  }

  private static int parse(String value) {
    if (value == null) return 0;
    try {
      return Integer.parseInt(value);
    } catch (NumberFormatException e) {
      return 0;
    }
  }
}
