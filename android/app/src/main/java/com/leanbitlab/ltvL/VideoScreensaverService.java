package com.leanbitlab.ltvL;

import android.graphics.Color;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.Environment;
import android.service.dreams.DreamService;
import android.view.Gravity;
import android.widget.FrameLayout;
import android.widget.VideoView;

import java.io.File;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;

/**
 * Screensaver that plays the video files found in a folder, in a loop, one
 * after the other.
 *
 * Folders searched (first one that contains videos wins):
 *   1. {app external files dir}/screensaver   (no storage permission needed)
 *   2. /sdcard/Movies/Screensaver             (needs READ_EXTERNAL_STORAGE)
 */
public class VideoScreensaverService extends DreamService {
    private static final String[] EXTENSIONS = {".mp4", ".mkv", ".webm", ".mov", ".m4v", ".3gp"};

    static final String PREFS = "video_screensaver";
    static final String PREF_CHOICE = "choice"; // "" = play all, otherwise a file name

    private FrameLayout container;
    private VideoView videoView;
    private List<File> videos = new ArrayList<>();
    private int index = 0;

    @Override
    public void onAttachedToWindow() {
        super.onAttachedToWindow();

        setInteractive(false);
        setFullscreen(true);
        setScreenBright(true);

        container = new FrameLayout(this);
        container.setBackgroundColor(Color.BLACK);
        setContentView(container);

        videos = listVideos(this);
        String choice = getSharedPreferences(PREFS, MODE_PRIVATE).getString(PREF_CHOICE, "");
        if (!choice.isEmpty()) {
            for (File f : videos) {
                if (f.getName().equals(choice)) {
                    // A single video loops forever (setLooping in onPrepared).
                    videos = new ArrayList<>(Collections.singletonList(f));
                    break;
                }
            }
        }
        if (videos.isEmpty()) {
            // Nothing to play: leave a black screen rather than crashing.
            return;
        }

        videoView = new VideoView(this);
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
                Gravity.CENTER);
        container.addView(videoView, lp);

        videoView.setOnPreparedListener(new MediaPlayer.OnPreparedListener() {
            @Override
            public void onPrepared(MediaPlayer mp) {
                mp.setVolume(0f, 0f); // screensaver stays silent
                mp.setLooping(videos.size() == 1);
                fillScreen(mp.getVideoWidth(), mp.getVideoHeight());
            }
        });
        videoView.setOnCompletionListener(new MediaPlayer.OnCompletionListener() {
            @Override
            public void onCompletion(MediaPlayer mp) {
                playNext();
            }
        });
        videoView.setOnErrorListener(new MediaPlayer.OnErrorListener() {
            @Override
            public boolean onError(MediaPlayer mp, int what, int extra) {
                // Skip a broken file; if every file is broken, stop trying.
                if (videos.size() > 1) {
                    videos.remove(index % videos.size());
                    index = index % videos.size();
                    play(videos.get(index));
                }
                return true;
            }
        });

        index = 0;
        play(videos.get(0));
    }

    /**
     * Center-crop: size the VideoView to the video's aspect ratio so that it
     * covers the whole screen; the parent clips whatever overflows.
     */
    private void fillScreen(int videoW, int videoH) {
        if (videoView == null || videoW <= 0 || videoH <= 0) return;
        int screenW = container.getWidth();
        int screenH = container.getHeight();
        if (screenW <= 0 || screenH <= 0) {
            android.util.DisplayMetrics m = getResources().getDisplayMetrics();
            screenW = m.widthPixels;
            screenH = m.heightPixels;
        }
        float scale = Math.max((float) screenW / videoW, (float) screenH / videoH);
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(
                Math.round(videoW * scale), Math.round(videoH * scale), Gravity.CENTER);
        videoView.setLayoutParams(lp);
    }

    private void playNext() {
        if (videos.isEmpty() || videoView == null) return;
        index = (index + 1) % videos.size();
        play(videos.get(index));
    }

    private void play(File file) {
        videoView.setVideoURI(Uri.fromFile(file));
        videoView.start();
    }

    @Override
    public void onDetachedFromWindow() {
        if (videoView != null) {
            videoView.stopPlayback();
            videoView = null;
        }
        super.onDetachedFromWindow();
    }

    static List<File> listVideos(android.content.Context ctx) {
        List<File> dirs = new ArrayList<>();
        File appDir = ctx.getExternalFilesDir(null);
        if (appDir != null) dirs.add(new File(appDir, "screensaver"));
        dirs.add(new File(Environment.getExternalStorageDirectory(), "Movies/Screensaver"));

        for (File dir : dirs) {
            File[] files = dir.listFiles();
            if (files == null) continue;
            List<File> found = new ArrayList<>();
            for (File f : files) {
                String name = f.getName().toLowerCase(Locale.ROOT);
                if (!f.isFile() || !f.canRead()) continue;
                for (String ext : EXTENSIONS) {
                    if (name.endsWith(ext)) {
                        found.add(f);
                        break;
                    }
                }
            }
            if (!found.isEmpty()) {
                Collections.sort(found);
                return found;
            }
        }
        return new ArrayList<>();
    }
}
