package com.leanbitlab.ltvL;

import android.Manifest;
import android.app.Activity;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Bundle;
import android.view.View;
import android.widget.AdapterView;
import android.widget.ArrayAdapter;
import android.widget.ListView;
import android.widget.TextView;

import java.io.File;
import java.util.ArrayList;
import java.util.List;

/**
 * Settings for the video screensaver: pick one video (it loops forever) or
 * "Play all videos" (the folder is looped as a playlist). D-pad friendly.
 */
public class VideoScreensaverSettingsActivity extends Activity {
    private static final int REQ_STORAGE = 1;

    private ListView listView;
    private TextView header;
    private final List<String> labels = new ArrayList<>();
    private final List<File> files = new ArrayList<>();

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setTitle("Video screensaver");

        android.widget.LinearLayout root = new android.widget.LinearLayout(this);
        root.setOrientation(android.widget.LinearLayout.VERTICAL);
        int pad = (int) (24 * getResources().getDisplayMetrics().density);
        root.setPadding(pad, pad, pad, pad);

        header = new TextView(this);
        header.setTextSize(20f);
        header.setPadding(0, 0, 0, pad / 2);
        root.addView(header);

        listView = new ListView(this);
        listView.setChoiceMode(ListView.CHOICE_MODE_SINGLE);
        root.addView(listView);
        setContentView(root);

        listView.setOnItemClickListener(new AdapterView.OnItemClickListener() {
            @Override
            public void onItemClick(AdapterView<?> parent, View view, int position, long id) {
                String value = position == 0 ? "" : files.get(position - 1).getName();
                prefs(VideoScreensaverSettingsActivity.this)
                        .edit().putString(VideoScreensaverService.PREF_CHOICE, value).apply();
                updateHeader();
            }
        });

        if (Build.VERSION.SDK_INT >= 23
                && checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE)
                != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{Manifest.permission.READ_EXTERNAL_STORAGE}, REQ_STORAGE);
        } else {
            load();
        }
    }

    @Override
    public void onRequestPermissionsResult(int code, String[] perms, int[] results) {
        super.onRequestPermissionsResult(code, perms, results);
        load();
    }

    private void load() {
        files.clear();
        files.addAll(VideoScreensaverService.listVideos(this));

        labels.clear();
        labels.add("Play all videos (loop playlist)");
        for (File f : files) labels.add(f.getName() + "  (loops forever)");

        listView.setAdapter(new ArrayAdapter<>(
                this, android.R.layout.simple_list_item_single_choice, labels));

        String saved = prefs(this).getString(VideoScreensaverService.PREF_CHOICE, "");
        int checked = 0;
        for (int i = 0; i < files.size(); i++) {
            if (files.get(i).getName().equals(saved)) checked = i + 1;
        }
        listView.setItemChecked(checked, true);
        listView.setSelection(checked);
        listView.requestFocus();
        updateHeader();
    }

    private void updateHeader() {
        String saved = prefs(this).getString(VideoScreensaverService.PREF_CHOICE, "");
        header.setText(files.isEmpty()
                ? "No videos found. Put .mp4 files in Movies/Screensaver."
                : "Choose what the screensaver plays");
        if (!files.isEmpty() && saved.isEmpty()) {
            header.append("\nCurrent: all videos");
        } else if (!saved.isEmpty()) {
            header.append("\nCurrent: " + saved);
        }
    }

    static SharedPreferences prefs(android.content.Context c) {
        return c.getSharedPreferences(VideoScreensaverService.PREFS, MODE_PRIVATE);
    }
}
