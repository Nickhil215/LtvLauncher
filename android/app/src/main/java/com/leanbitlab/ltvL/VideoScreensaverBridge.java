package com.leanbitlab.ltvL;

import android.content.ContentResolver;
import android.content.ContentUris;
import android.content.Context;
import android.content.SharedPreferences;
import android.database.Cursor;
import android.net.Uri;
import android.provider.MediaStore;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * Native side of the "Video screensaver" page in the launcher's settings.
 * Every method is blocking: call them from a background thread.
 */
final class VideoScreensaverBridge {
    private static final long MAX_DOWNLOAD_BYTES = 1024L * 1024L * 1024L; // 1 GB

    private VideoScreensaverBridge() {}

    static Map<String, Object> getState(Context ctx) {
        SharedPreferences p = VideoPlayerController.prefs(ctx);
        Map<String, Object> state = new HashMap<>();
        state.put("choice", p.getString(VideoPlayerController.K_CHOICE, ""));
        state.put("shuffle", p.getBoolean(VideoPlayerController.K_SHUFFLE, false));
        state.put("fit", p.getString(VideoPlayerController.K_FIT, "fill"));
        state.put("fade", p.getBoolean(VideoPlayerController.K_FADE, true));
        state.put("dim", p.getInt(VideoPlayerController.K_DIM, 0));
        state.put("useInClock", p.getBoolean(VideoPlayerController.K_IN_CLOCK, false));

        File appDir = VideoPlayerController.appVideoDir(ctx);
        List<Map<String, Object>> videos = new ArrayList<>();
        for (File f : VideoPlayerController.listVideos(ctx)) {
            Map<String, Object> v = new HashMap<>();
            v.put("name", f.getName());
            v.put("size", f.length());
            v.put("removable", appDir != null && f.getParentFile() != null
                    && f.getParentFile().equals(appDir));
            videos.add(v);
        }
        state.put("videos", videos);
        return state;
    }

    static void set(Context ctx, String key, Object value) {
        SharedPreferences.Editor e = VideoPlayerController.prefs(ctx).edit();
        switch (key) {
            case VideoPlayerController.K_CHOICE:
            case VideoPlayerController.K_FIT:
                e.putString(key, value == null ? "" : String.valueOf(value));
                break;
            case VideoPlayerController.K_SHUFFLE:
            case VideoPlayerController.K_FADE:
            case VideoPlayerController.K_IN_CLOCK:
                e.putBoolean(key, Boolean.TRUE.equals(value));
                break;
            case VideoPlayerController.K_DIM:
                int dim = value instanceof Number ? ((Number) value).intValue() : 0;
                e.putInt(key, Math.max(0, Math.min(VideoPlayerController.MAX_DIM, dim)));
                break;
            default:
                throw new IllegalArgumentException("Unknown option: " + key);
        }
        e.apply();
    }

    /** Videos anywhere on the device, from MediaStore. Needs the storage permission. */
    static List<Map<String, Object>> listDeviceVideos(Context ctx) {
        List<Map<String, Object>> out = new ArrayList<>();
        String[] cols = {MediaStore.Video.Media._ID, MediaStore.Video.Media.DISPLAY_NAME,
                MediaStore.Video.Media.SIZE, MediaStore.Video.Media.DURATION};
        try (Cursor c = ctx.getContentResolver().query(
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI, cols, null, null,
                MediaStore.Video.Media.DATE_ADDED + " DESC")) {
            if (c == null) return out;
            while (c.moveToNext() && out.size() < 300) {
                Map<String, Object> v = new HashMap<>();
                v.put("id", c.getLong(0));
                v.put("name", c.getString(1));
                v.put("size", c.getLong(2));
                v.put("durationMs", c.getLong(3));
                out.add(v);
            }
        }
        return out;
    }

    /** Copies a device video into the app's screensaver folder. */
    static String importVideo(Context ctx, long mediaId) throws IOException {
        Uri uri = ContentUris.withAppendedId(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, mediaId);
        String name = null;
        try (Cursor c = ctx.getContentResolver().query(
                uri, new String[]{MediaStore.Video.Media.DISPLAY_NAME}, null, null, null)) {
            if (c != null && c.moveToFirst()) name = c.getString(0);
        }
        File target = uniqueTarget(ctx, name == null ? "video.mp4" : name);
        try (InputStream in = ctx.getContentResolver().openInputStream(uri)) {
            if (in == null) throw new IOException("Cannot open video");
            copy(in, target, Long.MAX_VALUE);
        }
        return target.getName();
    }

    /** Downloads a video from an http(s) URL into the app's screensaver folder. */
    static String downloadVideo(Context ctx, String urlText) throws IOException {
        URL url = new URL(urlText.trim());
        String proto = url.getProtocol();
        if (!"https".equals(proto) && !"http".equals(proto)) {
            throw new IOException("Only http and https links are supported");
        }
        String last = url.getPath() == null ? "" : url.getPath();
        last = last.substring(last.lastIndexOf('/') + 1);
        HttpURLConnection conn = (HttpURLConnection) url.openConnection();
        conn.setConnectTimeout(15000);
        conn.setReadTimeout(30000);
        conn.setInstanceFollowRedirects(true);
        try {
            if (conn.getResponseCode() / 100 != 2) {
                throw new IOException("Server answered " + conn.getResponseCode());
            }
            long length = conn.getContentLengthLong();
            if (length > MAX_DOWNLOAD_BYTES) throw new IOException("File is larger than 1 GB");
            File target = uniqueTarget(ctx, last.isEmpty() ? "video.mp4" : last);
            try (InputStream in = conn.getInputStream()) {
                copy(in, target, MAX_DOWNLOAD_BYTES);
            }
            return target.getName();
        } finally {
            conn.disconnect();
        }
    }

    /** Only files in the app's own folder can be removed. */
    static boolean deleteVideo(Context ctx, String name) {
        File dir = VideoPlayerController.appVideoDir(ctx);
        if (dir == null || name == null || name.contains("/") || name.contains("\\")) return false;
        File f = new File(dir, name);
        boolean ok = f.isFile() && f.delete();
        SharedPreferences p = VideoPlayerController.prefs(ctx);
        if (ok && name.equals(p.getString(VideoPlayerController.K_CHOICE, ""))) {
            p.edit().putString(VideoPlayerController.K_CHOICE, "").apply();
        }
        return ok;
    }

    // ---------------------------------------------------------------------

    private static File uniqueTarget(Context ctx, String rawName) throws IOException {
        File dir = VideoPlayerController.appVideoDir(ctx);
        if (dir == null) throw new IOException("App storage is unavailable");
        if (!dir.exists() && !dir.mkdirs()) throw new IOException("Cannot create " + dir);

        String name = rawName.replaceAll("[\\\\/:*?\"<>|\\p{Cntrl}]", "_").trim();
        if (name.isEmpty()) name = "video.mp4";
        if (!VideoPlayerController.isVideoName(name)) name = name + ".mp4";

        int dot = name.lastIndexOf('.');
        String stem = name.substring(0, dot);
        String ext = name.substring(dot).toLowerCase(Locale.ROOT);
        File f = new File(dir, stem + ext);
        for (int i = 2; f.exists(); i++) f = new File(dir, stem + "_" + i + ext);
        return f;
    }

    /** Writes to a temporary file first so a failed copy never leaves a broken video behind. */
    private static void copy(InputStream in, File target, long maxBytes) throws IOException {
        File tmp = new File(target.getParentFile(), target.getName() + ".part");
        boolean done = false;
        try (OutputStream out = new FileOutputStream(tmp)) {
            byte[] buf = new byte[64 * 1024];
            long total = 0;
            int n;
            while ((n = in.read(buf)) > 0) {
                total += n;
                if (total > maxBytes) throw new IOException("File is larger than 1 GB");
                out.write(buf, 0, n);
            }
            done = true;
        } finally {
            if (!done) tmp.delete();
        }
        if (!tmp.renameTo(target)) {
            tmp.delete();
            throw new IOException("Cannot save " + target.getName());
        }
    }
}
