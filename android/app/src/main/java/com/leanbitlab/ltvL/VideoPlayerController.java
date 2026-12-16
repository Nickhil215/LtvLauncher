package com.leanbitlab.ltvL;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.Environment;
import android.util.DisplayMetrics;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.VideoView;

import java.io.File;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * Plays the user's screensaver videos inside a container. Shared by the video
 * dream ({@link VideoScreensaverService}) and the clock dream, so the choice
 * between clock and video can be made in the launcher's own settings.
 *
 * Options live in the "video_screensaver" SharedPreferences:
 *   choice  "" = all videos, otherwise one file name (loops forever)
 *   shuffle play the playlist in random order
 *   fit     "fill" (center-crop, default) or "fit" (letterbox)
 *   fade    fade through black between videos
 *   dim     0..80, percentage of black laid over the picture
 */
final class VideoPlayerController {
    static final String PREFS = "video_screensaver";
    static final String K_CHOICE = "choice";
    static final String K_SHUFFLE = "shuffle";
    static final String K_FIT = "fit";
    static final String K_FADE = "fade";
    static final String K_DIM = "dim";
    static final String K_IN_CLOCK = "use_in_clock";

    static final String APP_FOLDER = "screensaver";
    static final int MAX_DIM = 80;
    private static final long FADE_MS = 600;
    private static final String[] EXTENSIONS = {".mp4", ".mkv", ".webm", ".mov", ".m4v", ".3gp"};

    static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    /** The app's own folder, where imported and downloaded videos are stored. */
    static File appVideoDir(Context c) {
        File base = c.getExternalFilesDir(null);
        return base == null ? null : new File(base, APP_FOLDER);
    }

    static boolean isVideoName(String name) {
        String n = name.toLowerCase(Locale.ROOT);
        for (String ext : EXTENSIONS) {
            if (n.endsWith(ext)) return true;
        }
        return false;
    }

    /** Videos from the app folder and /sdcard/Movies/Screensaver, de-duplicated by name. */
    static List<File> listVideos(Context c) {
        List<File> dirs = new ArrayList<>();
        File appDir = appVideoDir(c);
        if (appDir != null) dirs.add(appDir);
        dirs.add(new File(Environment.getExternalStorageDirectory(), "Movies/Screensaver"));

        Map<String, File> byName = new LinkedHashMap<>();
        for (File dir : dirs) {
            File[] files = dir.listFiles();
            if (files == null) continue;
            for (File f : files) {
                if (f.isFile() && f.canRead() && isVideoName(f.getName())
                        && !byName.containsKey(f.getName())) {
                    byName.put(f.getName(), f);
                }
            }
        }
        List<File> out = new ArrayList<>(byName.values());
        Collections.sort(out);
        return out;
    }

    // ---------------------------------------------------------------------

    private final Context ctx;
    private final FrameLayout container;
    private VideoView videoView;
    private View dimView;
    private View fadeView;
    private List<File> playlist = new ArrayList<>();
    private int index = 0;
    private boolean fade;
    private boolean fill;
    private boolean shuffle;
    private boolean stopped = true;

    VideoPlayerController(Context ctx, FrameLayout container) {
        this.ctx = ctx;
        this.container = container;
    }

    /** @return false when there is nothing to play. */
    boolean start() {
        SharedPreferences p = prefs(ctx);
        shuffle = p.getBoolean(K_SHUFFLE, false);
        fill = !"fit".equals(p.getString(K_FIT, "fill"));
        fade = p.getBoolean(K_FADE, true);
        int dim = Math.max(0, Math.min(MAX_DIM, p.getInt(K_DIM, 0)));

        playlist = buildPlaylist(p.getString(K_CHOICE, ""));
        if (playlist.isEmpty()) return false;

        stopped = false;

        videoView = new VideoView(ctx);
        container.addView(videoView, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT, Gravity.CENTER));

        dimView = overlay(dim / 100f);
        fadeView = overlay(0f);

        videoView.setOnPreparedListener(new MediaPlayer.OnPreparedListener() {
            @Override
            public void onPrepared(MediaPlayer mp) {
                mp.setVolume(0f, 0f); // screensaver stays silent
                mp.setLooping(playlist.size() == 1); // one video loops forever
                applyScaling(mp.getVideoWidth(), mp.getVideoHeight());
                fadeTo(0f, null);
            }
        });
        videoView.setOnCompletionListener(new MediaPlayer.OnCompletionListener() {
            @Override
            public void onCompletion(MediaPlayer mp) {
                advance();
            }
        });
        videoView.setOnErrorListener(new MediaPlayer.OnErrorListener() {
            @Override
            public boolean onError(MediaPlayer mp, int what, int extra) {
                // Drop the broken file; stop if nothing playable is left.
                if (playlist.size() > 1) {
                    playlist.remove(index % playlist.size());
                    index = index % playlist.size();
                    playCurrent();
                }
                return true;
            }
        });

        index = 0;
        playCurrent();
        return true;
    }

    void stop() {
        stopped = true;
        if (fadeView != null) fadeView.animate().cancel();
        if (videoView != null) {
            videoView.stopPlayback();
            container.removeView(videoView);
            videoView = null;
        }
        if (dimView != null) container.removeView(dimView);
        if (fadeView != null) container.removeView(fadeView);
        dimView = null;
        fadeView = null;
    }

    private List<File> buildPlaylist(String choice) {
        List<File> all = listVideos(ctx);
        List<File> list = all;
        if (!choice.isEmpty()) {
            for (File f : all) {
                if (f.getName().equals(choice)) {
                    list = Collections.singletonList(f);
                    break;
                }
            }
        }
        list = new ArrayList<>(list);
        if (shuffle && list.size() > 1) Collections.shuffle(list);
        return list;
    }

    private View overlay(float alpha) {
        View v = new View(ctx);
        v.setBackgroundColor(Color.BLACK);
        v.setAlpha(alpha);
        container.addView(v, new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        return v;
    }

    private void advance() {
        if (stopped || playlist.isEmpty()) return;
        Runnable next = new Runnable() {
            @Override
            public void run() {
                if (stopped) return;
                index++;
                if (index >= playlist.size()) {
                    index = 0;
                    if (shuffle && playlist.size() > 1) Collections.shuffle(playlist);
                }
                playCurrent();
            }
        };
        if (fade && playlist.size() > 1) {
            fadeTo(1f, next); // fade out to black, then switch video
        } else {
            next.run();
        }
    }

    private void playCurrent() {
        if (stopped || videoView == null || playlist.isEmpty()) return;
        videoView.setVideoURI(Uri.fromFile(playlist.get(index)));
        videoView.start();
    }

    private void fadeTo(float alpha, final Runnable end) {
        if (fadeView == null) {
            if (end != null) end.run();
            return;
        }
        if (!fade && end == null) return;
        fadeView.animate().cancel();
        if (!fade) {
            fadeView.setAlpha(alpha);
            if (end != null) end.run();
            return;
        }
        fadeView.animate().alpha(alpha).setDuration(FADE_MS).withEndAction(new Runnable() {
            @Override
            public void run() {
                if (end != null) end.run();
            }
        }).start();
    }

    /** "fill" sizes the video to cover the screen (overflow is clipped); "fit" letterboxes. */
    private void applyScaling(int videoW, int videoH) {
        if (videoView == null || videoW <= 0 || videoH <= 0) return;
        FrameLayout.LayoutParams lp;
        if (fill) {
            int screenW = container.getWidth();
            int screenH = container.getHeight();
            if (screenW <= 0 || screenH <= 0) {
                DisplayMetrics m = ctx.getResources().getDisplayMetrics();
                screenW = m.widthPixels;
                screenH = m.heightPixels;
            }
            float scale = Math.max((float) screenW / videoW, (float) screenH / videoH);
            lp = new FrameLayout.LayoutParams(
                    Math.round(videoW * scale), Math.round(videoH * scale), Gravity.CENTER);
        } else {
            lp = new FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    FrameLayout.LayoutParams.MATCH_PARENT, Gravity.CENTER);
        }
        videoView.setLayoutParams(lp);
    }
}
