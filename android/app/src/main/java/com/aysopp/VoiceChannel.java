package com.aysopp;

import android.Manifest;
import android.app.Activity;
import android.content.pm.PackageManager;
import android.media.MediaPlayer;
import android.media.MediaRecorder;
import android.os.SystemClock;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodChannel;
import java.io.File;
import java.util.HashMap;

/** تسجيل الرسائل الصوتية وتشغيلها بدون مكتبات خارجية. */
public class VoiceChannel {
  private static final int AUDIO_PERMISSION_REQUEST = 1002;

  private final Activity activity;
  private final MethodChannel channel;
  private MediaRecorder recorder;
  private MediaPlayer player;
  private File file;
  private long startedAt;

  VoiceChannel(Activity activity, BinaryMessenger messenger) {
    this.activity = activity;
    channel = new MethodChannel(messenger, "aysopp/voice");
    channel.setMethodCallHandler((call, result) -> {
      switch (call.method) {
        case "start":
          start(result);
          break;
        case "stop":
          stop(result);
          break;
        case "cancel":
          cancel();
          result.success(true);
          break;
        case "play":
          play(call.argument("url"), result);
          break;
        case "stopPlay":
          stopPlay();
          result.success(true);
          break;
        default:
          result.notImplemented();
      }
    });
  }

  private void start(MethodChannel.Result result) {
    if (ContextCompat.checkSelfPermission(activity, Manifest.permission.RECORD_AUDIO)
        != PackageManager.PERMISSION_GRANTED) {
      ActivityCompat.requestPermissions(
          activity,
          new String[] { Manifest.permission.RECORD_AUDIO },
          AUDIO_PERMISSION_REQUEST);
      result.success("permission");
      return;
    }
    stopPlay();
    cancel();
    try {
      file = new File(activity.getCacheDir(), "voice_" + System.currentTimeMillis() + ".m4a");
      recorder = new MediaRecorder();
      recorder.setAudioSource(MediaRecorder.AudioSource.MIC);
      recorder.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4);
      recorder.setAudioEncoder(MediaRecorder.AudioEncoder.AAC);
      recorder.setAudioEncodingBitRate(64000);
      recorder.setAudioSamplingRate(44100);
      recorder.setOutputFile(file.getAbsolutePath());
      recorder.prepare();
      recorder.start();
      startedAt = SystemClock.elapsedRealtime();
      result.success("ok");
    } catch (Exception e) {
      cancel();
      result.success("error");
    }
  }

  private void stop(MethodChannel.Result result) {
    if (recorder == null) {
      result.success(null);
      return;
    }
    long ms = SystemClock.elapsedRealtime() - startedAt;
    try {
      recorder.stop();
      recorder.release();
      recorder = null;
      HashMap<String, Object> map = new HashMap<>();
      map.put("path", file.getAbsolutePath());
      map.put("ms", (int) ms);
      result.success(map);
    } catch (RuntimeException e) {
      // تسجيل قصير جداً
      cancel();
      result.success(null);
    }
  }

  void cancel() {
    if (recorder == null) return;
    try {
      recorder.stop();
    } catch (RuntimeException ignored) {
    }
    recorder.release();
    recorder = null;
    if (file != null) file.delete();
  }

  private void play(String url, MethodChannel.Result result) {
    stopPlay();
    if (url == null) {
      result.success(false);
      return;
    }
    try {
      player = new MediaPlayer();
      player.setDataSource(url);
      player.setOnPreparedListener(MediaPlayer::start);
      player.setOnCompletionListener(p -> finishPlay());
      player.setOnErrorListener((p, what, extra) -> {
        finishPlay();
        return true;
      });
      player.prepareAsync();
      result.success(true);
    } catch (Exception e) {
      stopPlay();
      result.success(false);
    }
  }

  private void finishPlay() {
    stopPlay();
    channel.invokeMethod("done", null);
  }

  void stopPlay() {
    if (player == null) return;
    player.release();
    player = null;
  }

  /** عند خروج التطبيق للخلفية: إيقاف التسجيل والتشغيل */
  void release() {
    cancel();
    if (player != null) finishPlay();
  }
}
