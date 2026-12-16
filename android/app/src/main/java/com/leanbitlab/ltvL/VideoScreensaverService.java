package com.leanbitlab.ltvL;

import android.graphics.Color;
import android.service.dreams.DreamService;
import android.widget.FrameLayout;

/**
 * Screensaver that plays the user's videos. All behaviour (playlist, loop,
 * shuffle, fade, fill/fit, dimming) lives in {@link VideoPlayerController};
 * options are changed in the launcher's Display settings.
 */
public class VideoScreensaverService extends DreamService {
    private VideoPlayerController player;

    @Override
    public void onAttachedToWindow() {
        super.onAttachedToWindow();

        setInteractive(false);
        setFullscreen(true);
        setScreenBright(true);

        FrameLayout container = new FrameLayout(this);
        container.setBackgroundColor(Color.BLACK);
        setContentView(container);

        player = new VideoPlayerController(this, container);
        player.start(); // with no videos the screen simply stays black
    }

    @Override
    public void onDetachedFromWindow() {
        if (player != null) {
            player.stop();
            player = null;
        }
        super.onDetachedFromWindow();
    }
}
