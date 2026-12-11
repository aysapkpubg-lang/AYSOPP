package com.aysopp;

import android.content.Context;
import android.content.SharedPreferences;
import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioTrack;

/** نغمتا الإرسال والاستلام: تُولَّدان برمجياً، وإعداد التشغيل محفوظ على الجهاز. */
final class ChatSoundPlayer {

  private static final int RATE = 44100;
  private static final String PREFS = "aysopp_sounds";
  private static final String KEY_ENABLED = "enabled";

  private final Context context;
  private AudioTrack send;
  private AudioTrack receive;

  ChatSoundPlayer(Context context) {
    this.context = context.getApplicationContext();
  }

  private SharedPreferences prefs() {
    return context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
  }

  boolean isEnabled() {
    return prefs().getBoolean(KEY_ENABLED, true);
  }

  void setEnabled(boolean enabled) {
    prefs().edit().putBoolean(KEY_ENABLED, enabled).apply();
  }

  void play(boolean incoming) {
    if (!isEnabled()) return;
    // لا صوت والهاتف على الصامت أو الاهتزاز
    AudioManager audio = (AudioManager) context.getSystemService(Context.AUDIO_SERVICE);
    if (audio != null && audio.getRingerMode() != AudioManager.RINGER_MODE_NORMAL) return;
    try {
      AudioTrack track;
      if (incoming) {
        if (receive == null) receive = build(new double[] {880, 1175}, 75);
        track = receive;
      } else {
        if (send == null) send = build(new double[] {660, 990}, 45);
        track = send;
      }
      track.stop();
      track.reloadStaticData();
      track.play();
    } catch (RuntimeException e) {
      // تعذر تشغيل الصوت على هذا الجهاز: نتجاهله
    }
  }

  private static AudioTrack build(double[] notes, int noteMillis) {
    int perNote = RATE * noteMillis / 1000;
    short[] data = new short[perNote * notes.length];
    for (int n = 0; n < notes.length; n++) {
      for (int i = 0; i < perNote; i++) {
        // تلاشٍ ناعم في البداية والنهاية حتى لا تُسمع طقطقة
        double envelope = Math.sin(Math.PI * i / perNote);
        double wave = Math.sin(2 * Math.PI * notes[n] * i / RATE);
        data[n * perNote + i] = (short) (wave * envelope * 0.22 * Short.MAX_VALUE);
      }
    }
    AudioTrack track = new AudioTrack(
        new AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build(),
        new AudioFormat.Builder()
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setSampleRate(RATE)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .build(),
        data.length * 2,
        AudioTrack.MODE_STATIC,
        AudioManager.AUDIO_SESSION_ID_GENERATE);
    track.write(data, 0, data.length);
    return track;
  }
}
