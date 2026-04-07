package com.cordova.rtspplayer;

import android.app.Activity;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.View;
import android.view.WindowManager;
import android.view.animation.AlphaAnimation;
import android.view.animation.Animation;
import android.widget.FrameLayout;
import android.widget.ImageButton;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.OptIn;
import androidx.media3.common.MediaItem;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.rtsp.RtspMediaSource;
import androidx.media3.ui.PlayerView;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Activity that plays RTSP streams using ExoPlayer Media3
 * with full UI controls for dashcam functionality
 */
public class RtspPlayerActivity extends Activity {
    
    private static final String TAG = "RtspPlayerActivity";
    
    // Intent extras
    public static final String EXTRA_FRONT_URL = "front_url";
    public static final String EXTRA_REAR_URL = "rear_url";
    public static final String EXTRA_INITIAL_CAMERA = "initial_camera";
    public static final String EXTRA_TITLE = "title";
    public static final String EXTRA_API_BASE_URL = "api_base_url";
    
    // Result extras
    public static final String EXTRA_ERROR = "error";
    public static final String EXTRA_ACTION = "action";
    public static final String EXTRA_CAMERA = "camera";
    
    // Actions for callbacks
    public static final String ACTION_STOP = "com.cordova.rtspplayer.STOP";
    public static final String ACTION_PHOTO = "PHOTO";
    public static final String ACTION_PHOTO_SUCCESS = "PHOTO_SUCCESS";
    public static final String ACTION_PHOTO_FAILED = "PHOTO_FAILED";
    public static final String ACTION_RECORD_START = "RECORD_START";
    public static final String ACTION_RECORD_STOP = "RECORD_STOP";
    public static final String ACTION_RECORD_SUCCESS = "RECORD_SUCCESS";
    public static final String ACTION_RECORD_FAILED = "RECORD_FAILED";
    public static final String ACTION_CAMERA_SWITCHED = "CAMERA_SWITCHED";
    public static final String ACTION_ORIENTATION_CHANGED = "ORIENTATION_CHANGED";
    
    // Player
    private ExoPlayer player;
    private PlayerView playerView;
    private ProgressBar loadingIndicator;
    private TextView errorView;
    
    // UI elements
    private ImageButton backButton;
    private TextView titleView;
    private LinearLayout recordingIndicator;
    private View recordingDot;
    private TextView cameraLabel;
    private FrameLayout photoButton;
    private FrameLayout recordButton;
    private FrameLayout cameraSwitchBottomButton;
    private ImageView recordIcon;
    private ImageView cameraSwitchIcon;
    
    // State
    private String frontUrl;
    private String rearUrl;
    private String apiBaseUrl = "http://192.168.0.1";
    private String currentCamera = "front";
    private int camNum = 1; // Number of cameras (from getcamnum.cgi)
    private boolean isRecording = false;
    private boolean isRecordingInProgress = false; // Prevent double clicks
    private boolean isSwitchingCamera = false; // Prevent double clicks on camera switch
    private Handler handler = new Handler(Looper.getMainLooper());
    private Animation blinkAnimation;
    private ExecutorService executor = Executors.newSingleThreadExecutor();
    
    private BroadcastReceiver commandReceiver = new BroadcastReceiver() {
        @Override
        public void onReceive(Context context, Intent intent) {
            String action = intent.getAction();
            if (ACTION_STOP.equals(action)) {
                finish();
            }
        }
    };
    
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        
        // Get layout resource ID dynamically
        int layoutId = getResources().getIdentifier("activity_rtsp_player", "layout", getPackageName());
        setContentView(layoutId);
        
        // Fullscreen immersive mode
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        hideSystemUI();
        
        // Get intent extras
        Intent intent = getIntent();
        frontUrl = intent.getStringExtra(EXTRA_FRONT_URL);
        rearUrl = intent.getStringExtra(EXTRA_REAR_URL);
        currentCamera = intent.getStringExtra(EXTRA_INITIAL_CAMERA);
        if (currentCamera == null) currentCamera = "front";
        
        String baseUrl = intent.getStringExtra(EXTRA_API_BASE_URL);
        if (baseUrl != null && !baseUrl.isEmpty()) {
            apiBaseUrl = baseUrl;
        }
        
        String title = intent.getStringExtra(EXTRA_TITLE);
        
        // Find views
        findViews();
        
        // Setup UI
        setupUI(title);
        
        // Setup click listeners
        setupClickListeners();
        
        // Setup blink animation for recording indicator
        setupBlinkAnimation();
        
        // Register broadcast receiver
        IntentFilter filter = new IntentFilter(ACTION_STOP);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(commandReceiver, filter, Context.RECEIVER_NOT_EXPORTED);
        } else {
            registerReceiver(commandReceiver, filter);
        }
        
        // Initialize player
        initializePlayer();
    }
    
    private void findViews() {
        playerView = findViewById(getId("player_view"));
        loadingIndicator = findViewById(getId("loading_indicator"));
        errorView = findViewById(getId("error_view"));
        backButton = findViewById(getId("back_button"));
        titleView = findViewById(getId("title_view"));
        recordingIndicator = findViewById(getId("recording_indicator"));
        recordingDot = findViewById(getId("recording_dot"));
        cameraLabel = findViewById(getId("camera_label"));
        photoButton = findViewById(getId("photo_button"));
        recordButton = findViewById(getId("record_button"));
        cameraSwitchBottomButton = findViewById(getId("camera_switch_bottom_button"));
        recordIcon = findViewById(getId("record_icon"));
        cameraSwitchIcon = findViewById(getId("camera_switch_icon"));
    }
    
    private int getId(String name) {
        return getResources().getIdentifier(name, "id", getPackageName());
    }
    
    private int getDrawable(String name) {
        return getResources().getIdentifier(name, "drawable", getPackageName());
    }
    
    private void setupUI(String title) {
        // Set title
        if (title != null && !title.isEmpty()) {
            titleView.setText(title);
        }
        
        // Update camera label
        updateCameraLabel();
        
        // Camera switch button hidden by default, check camera count
        cameraSwitchBottomButton.setVisibility(View.GONE);
        cameraLabel.setVisibility(View.GONE);
        checkCameraCount();
    }
    
    private void setupClickListeners() {
        // Back button
        backButton.setOnClickListener(v -> finish());
        
        // Camera switch (bottom bar)
        cameraSwitchBottomButton.setOnClickListener(v -> switchCamera());
        
        // Photo button - takes photo directly via HTTP
        photoButton.setOnClickListener(v -> takePhoto());
        
        // Record button - start/stop recording via HTTP
        recordButton.setOnClickListener(v -> toggleRecording());
    }
    
    private void setupBlinkAnimation() {
        blinkAnimation = new AlphaAnimation(1.0f, 0.3f);
        blinkAnimation.setDuration(500);
        blinkAnimation.setRepeatMode(Animation.REVERSE);
        blinkAnimation.setRepeatCount(Animation.INFINITE);
    }
    
    private void hideSystemUI() {
        View decorView = getWindow().getDecorView();
        decorView.setSystemUiVisibility(
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
            | View.SYSTEM_UI_FLAG_LAYOUT_STABLE
            | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
            | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
            | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
            | View.SYSTEM_UI_FLAG_FULLSCREEN
        );
    }
    
    private void updateCameraLabel() {
        String label = "front".equals(currentCamera) ? "Front" : "Rear";
        cameraLabel.setText(label);
    }
    
    private String getCurrentUrl() {
        // For Hisnet cameras, the RTSP URL is the same for both front and rear.
        // The physical camera is switched via getcamchnl.cgi API call.
        // So we always return frontUrl (the primary stream URL).
        return frontUrl;
    }
    
    /**
     * Take photo by calling dashcam API directly
     */
    private void takePhoto() {
        showToast("Taking photo...");
        sendActionResult(ACTION_PHOTO);
        
        executor.execute(() -> {
            boolean success = false;
            try {
                String photoUrl = apiBaseUrl + "/cgi-bin/hisnet/workmodecmd.cgi?-cmd=trigger";
                Log.d(TAG, "Taking photo: " + photoUrl);
                
                URL url = new URL(photoUrl);
                HttpURLConnection connection = (HttpURLConnection) url.openConnection();
                connection.setRequestMethod("GET");
                connection.setConnectTimeout(5000);
                connection.setReadTimeout(5000);
                
                int responseCode = connection.getResponseCode();
                
                if (responseCode == 200) {
                    BufferedReader reader = new BufferedReader(new InputStreamReader(connection.getInputStream()));
                    StringBuilder response = new StringBuilder();
                    String line;
                    while ((line = reader.readLine()) != null) {
                        response.append(line);
                    }
                    reader.close();
                    
                    String responseText = response.toString();
                    success = responseText.contains("Success") || responseCode == 200;
                    Log.d(TAG, "Photo response: " + responseText);
                }
                
                connection.disconnect();
                
            } catch (Exception e) {
                Log.e(TAG, "Photo error: " + e.getMessage(), e);
            }
            
            final boolean photoSuccess = success;
            handler.post(() -> {
                if (photoSuccess) {
                    showToast("Photo saved!");
                    sendActionResult(ACTION_PHOTO_SUCCESS);
                } else {
                    showToast("Photo failed");
                    sendActionResult(ACTION_PHOTO_FAILED);
                }
            });
        });
    }
    
    /**
     * Check how many cameras the dashcam has via getcamnum.cgi
     * If camnum >= 2, show the camera switch button
     */
    private void checkCameraCount() {
        executor.execute(() -> {
            try {
                String camNumUrl = apiBaseUrl + "/cgi-bin/hisnet/getcamnum.cgi";
                Log.d(TAG, "Checking camera count: " + camNumUrl);
                
                URL url = new URL(camNumUrl);
                HttpURLConnection connection = (HttpURLConnection) url.openConnection();
                connection.setRequestMethod("GET");
                connection.setConnectTimeout(5000);
                connection.setReadTimeout(5000);
                
                int responseCode = connection.getResponseCode();
                
                if (responseCode == 200) {
                    BufferedReader reader = new BufferedReader(new InputStreamReader(connection.getInputStream()));
                    StringBuilder response = new StringBuilder();
                    String line;
                    while ((line = reader.readLine()) != null) {
                        response.append(line);
                    }
                    reader.close();
                    
                    // Parse: var camnum="2";
                    String responseText = response.toString();
                    Log.d(TAG, "Camera count response: " + responseText);
                    
                    int num = 1;
                    int startIdx = responseText.indexOf("camnum=\"");
                    if (startIdx >= 0) {
                        startIdx += 8; // length of camnum="
                        int endIdx = responseText.indexOf("\"", startIdx);
                        if (endIdx > startIdx) {
                            try {
                                num = Integer.parseInt(responseText.substring(startIdx, endIdx));
                            } catch (NumberFormatException e) {
                                Log.e(TAG, "Failed to parse camnum", e);
                            }
                        }
                    }
                    
                    final int finalNum = num;
                    handler.post(() -> {
                        camNum = finalNum;
                        Log.d(TAG, "Camera count: " + camNum);
                        if (camNum >= 2) {
                            cameraSwitchBottomButton.setVisibility(View.VISIBLE);
                            cameraLabel.setVisibility(View.VISIBLE);
                        }
                    });
                }
                
                connection.disconnect();
                
            } catch (Exception e) {
                Log.e(TAG, "Error checking camera count: " + e.getMessage(), e);
            }
        });
    }
    
    /**
     * Switch between front and rear camera.
     * 
     * Hisnet camera uses getcamchnl.cgi to switch which physical camera
     * outputs to the same RTSP stream URL.
     * 
     * Sequence (from PCAP analysis):
     * 1. TEARDOWN current RTSP stream (release ExoPlayer)
     * 2. Call getcamchnl.cgi?&-camid=0 (front) or getcamchnl.cgi?&-camid=1 (rear)
     * 3. Reconnect to same RTSP URL: rtsp://192.168.0.1:554/livestream/1
     */
    private void switchCamera() {
        if (isSwitchingCamera) {
            Log.d(TAG, "Camera switch already in progress, ignoring");
            return;
        }
        
        isSwitchingCamera = true;
        
        // Toggle camera state
        currentCamera = "front".equals(currentCamera) ? "rear" : "front";
        updateCameraLabel();
        
        String label = "front".equals(currentCamera) ? "Front" : "Rear";
        showToast("Switching to " + label + " camera...");
        
        // Step 1: Release player (triggers TEARDOWN)
        if (player != null) {
            player.release();
            player = null;
        }
        
        loadingIndicator.setVisibility(View.VISIBLE);
        errorView.setVisibility(View.GONE);
        
        // Step 2: Call getcamchnl.cgi to switch camera on hardware
        int camId = "front".equals(currentCamera) ? 0 : 1;
        
        executor.execute(() -> {
            boolean success = false;
            try {
                String switchUrl = apiBaseUrl + "/cgi-bin/hisnet/getcamchnl.cgi?&-camid=" + camId;
                Log.d(TAG, "Switching camera: " + switchUrl);
                
                URL url = new URL(switchUrl);
                HttpURLConnection connection = (HttpURLConnection) url.openConnection();
                connection.setRequestMethod("GET");
                connection.setConnectTimeout(5000);
                connection.setReadTimeout(5000);
                
                int responseCode = connection.getResponseCode();
                
                if (responseCode == 200) {
                    BufferedReader reader = new BufferedReader(new InputStreamReader(connection.getInputStream()));
                    StringBuilder response = new StringBuilder();
                    String line;
                    while ((line = reader.readLine()) != null) {
                        response.append(line);
                    }
                    reader.close();
                    
                    String responseText = response.toString();
                    Log.d(TAG, "Camera switch response: " + responseText);
                    
                    // Response: var camchnl="1"; — success if we get any camchnl value
                    success = responseText.contains("camchnl=");
                    
                    // Also accept HTTP 200 as success
                    if (!success && responseCode == 200) {
                        success = true;
                    }
                }
                
                connection.disconnect();
                
            } catch (Exception e) {
                Log.e(TAG, "Camera switch error: " + e.getMessage(), e);
            }
            
            final boolean switchSuccess = success;
            
            // Step 3: Reconnect to RTSP stream (same URL, hardware switched the camera)
            handler.post(() -> {
                isSwitchingCamera = false;
                
                if (switchSuccess) {
                    initializePlayer();
                    sendActionResult(ACTION_CAMERA_SWITCHED);
                } else {
                    // Revert camera state on failure
                    currentCamera = "front".equals(currentCamera) ? "rear" : "front";
                    updateCameraLabel();
                    loadingIndicator.setVisibility(View.GONE);
                    showToast("Failed to switch camera");
                }
            });
        });
    }
    
    /**
     * Toggle recording by calling dashcam API
     * Start: /cgi-bin/hisnet/workmodecmd.cgi?-cmd=start
     * Stop:  /cgi-bin/hisnet/workmodecmd.cgi?-cmd=stop
     */
    private void toggleRecording() {
        // Prevent double clicks while request is in progress
        if (isRecordingInProgress) {
            Log.d(TAG, "Recording toggle already in progress, ignoring");
            return;
        }
        
        isRecordingInProgress = true;
        
        // Determine which action to take
        final boolean startRecording = !isRecording;
        final String cmd = startRecording ? "start" : "stop";
        
        showToast(startRecording ? "Starting recording..." : "Stopping recording...");
        
        executor.execute(() -> {
            boolean success = false;
            String responseText = "";
            
            try {
                String recordUrl = apiBaseUrl + "/cgi-bin/hisnet/workmodecmd.cgi?-cmd=" + cmd;
                Log.d(TAG, "Recording command: " + recordUrl);
                
                URL url = new URL(recordUrl);
                HttpURLConnection connection = (HttpURLConnection) url.openConnection();
                connection.setRequestMethod("GET");
                connection.setConnectTimeout(5000);
                connection.setReadTimeout(5000);
                
                int responseCode = connection.getResponseCode();
                Log.d(TAG, "Recording response code: " + responseCode);
                
                if (responseCode == 200) {
                    BufferedReader reader = new BufferedReader(new InputStreamReader(connection.getInputStream()));
                    StringBuilder response = new StringBuilder();
                    String line;
                    while ((line = reader.readLine()) != null) {
                        response.append(line);
                    }
                    reader.close();
                    
                    responseText = response.toString();
                    Log.d(TAG, "Recording response: " + responseText);
                    
                    // Consider success if:
                    // - Response contains "Success" or "OK"
                    // - OR response code is 200 (some cameras don't return text)
                    success = responseText.toLowerCase().contains("success") 
                           || responseText.toLowerCase().contains("ok")
                           || responseText.isEmpty(); // Some cameras return empty on success
                    
                    // If response code is 200, treat as success even without text
                    if (!success && responseCode == 200) {
                        success = true;
                    }
                }
                
                connection.disconnect();
                
            } catch (Exception e) {
                Log.e(TAG, "Recording error: " + e.getMessage(), e);
            }
            
            final boolean recordSuccess = success;
            final String finalResponse = responseText;
            
            handler.post(() -> {
                isRecordingInProgress = false;
                
                if (recordSuccess) {
                    // Update state
                    isRecording = startRecording;
                    updateRecordingUI();
                    
                    if (startRecording) {
                        showToast("Recording started");
                        sendActionResult(ACTION_RECORD_START);
                    } else {
                        showToast("Recording stopped");
                        sendActionResult(ACTION_RECORD_STOP);
                    }
                    sendActionResult(ACTION_RECORD_SUCCESS);
                } else {
                    showToast("Recording " + (startRecording ? "start" : "stop") + " failed");
                    Log.e(TAG, "Recording failed. Response: " + finalResponse);
                    sendActionResult(ACTION_RECORD_FAILED);
                }
            });
        });
    }
    
    private void updateRecordingUI() {
        if (isRecording) {
            // Show recording indicator with blink
            recordingIndicator.setVisibility(View.VISIBLE);
            recordingDot.startAnimation(blinkAnimation);
            
            // Change record button to red with white icon
            recordButton.setBackgroundResource(getDrawable("bg_record_button_active"));
            recordIcon.setColorFilter(Color.WHITE);
        } else {
            // Hide recording indicator
            recordingIndicator.setVisibility(View.GONE);
            recordingDot.clearAnimation();
            
            // Restore record button to white with black icon
            recordButton.setBackgroundResource(getDrawable("bg_record_button"));
            recordIcon.setColorFilter(Color.BLACK);
        }
    }
    
    /**
     * Set recording state from external source (e.g., JS callback)
     */
    public void setRecordingState(boolean recording) {
        isRecording = recording;
        handler.post(this::updateRecordingUI);
    }
    
    private void sendActionResult(String action) {
        Intent resultIntent = new Intent();
        resultIntent.putExtra(EXTRA_ACTION, action);
        resultIntent.putExtra(EXTRA_CAMERA, currentCamera);
        setResult(RESULT_OK, resultIntent);
        
        // For actions that don't close activity, we need to send via broadcast
        Intent broadcastIntent = new Intent("com.cordova.rtspplayer.ACTION");
        broadcastIntent.putExtra(EXTRA_ACTION, action);
        broadcastIntent.putExtra(EXTRA_CAMERA, currentCamera);
        //broadcastIntent.putExtra("isLandscape", isLandscape);
        broadcastIntent.putExtra("isLandscape", false);
        sendBroadcast(broadcastIntent);
    }
    
    @OptIn(markerClass = UnstableApi.class)
    private void initializePlayer() {
        String url = getCurrentUrl();
        
        if (url == null || url.isEmpty()) {
            showError("No RTSP URL provided for " + currentCamera + " camera");
            return;
        }
        
        Log.d(TAG, "Initializing player with URL: " + url);
        
        try {
            // Create ExoPlayer instance
            player = new ExoPlayer.Builder(this).build();
            
            // Bind player to view
            playerView.setPlayer(player);
            
            // Create RTSP media source
            MediaItem mediaItem = MediaItem.fromUri(Uri.parse(url));
            
            RtspMediaSource mediaSource = new RtspMediaSource.Factory()
                    .setForceUseRtpTcp(true)
                    .setDebugLoggingEnabled(true)
                    .createMediaSource(mediaItem);
            
            // Add player listener
            player.addListener(new Player.Listener() {
                @Override
                public void onPlaybackStateChanged(int playbackState) {
                    Log.d(TAG, "Playback state: " + playbackState);
                    
                    switch (playbackState) {
                        case Player.STATE_BUFFERING:
                            loadingIndicator.setVisibility(View.VISIBLE);
                            errorView.setVisibility(View.GONE);
                            break;
                        case Player.STATE_READY:
                            loadingIndicator.setVisibility(View.GONE);
                            errorView.setVisibility(View.GONE);
                            // Send PLAYING status
                            Intent playingIntent = new Intent("com.cordova.rtspplayer.STATUS");
                            playingIntent.putExtra("status", "PLAYING");
                            sendBroadcast(playingIntent);
                            break;
                        case Player.STATE_ENDED:
                            break;
                        case Player.STATE_IDLE:
                            break;
                    }
                }
                
                @Override
                public void onPlayerError(PlaybackException error) {
                    Log.e(TAG, "Player error: " + error.getMessage(), error);
                    showError("Playback error: " + error.getMessage());
                }
            });
            
            // Set media source and prepare
            player.setMediaSource(mediaSource);
            player.prepare();
            player.play();
            
        } catch (Exception e) {
            Log.e(TAG, "Error initializing player", e);
            showError("Failed to initialize player: " + e.getMessage());
        }
    }
    
    private void showError(String message) {
        loadingIndicator.setVisibility(View.GONE);
        errorView.setText(message);
        errorView.setVisibility(View.VISIBLE);
        
        showToast(message);
        
        // Set result with error
        Intent resultIntent = new Intent();
        resultIntent.putExtra(EXTRA_ERROR, message);
        setResult(RESULT_CANCELED, resultIntent);
    }
    
    private void showToast(String message) {
        Toast.makeText(this, message, Toast.LENGTH_SHORT).show();
    }
    
    @Override
    protected void onResume() {
        super.onResume();
        hideSystemUI();
        if (player != null) {
            player.play();
        }
    }
    
    @Override
    protected void onPause() {
        super.onPause();
        if (player != null) {
            player.pause();
        }
    }
    
    @Override
    protected void onDestroy() {
        super.onDestroy();
        
        if (recordingDot != null) {
            recordingDot.clearAnimation();
        }
        
        try {
            unregisterReceiver(commandReceiver);
        } catch (Exception e) {
            // Receiver not registered
        }
        
        if (player != null) {
            player.release();
            player = null;
        }
        
        if (executor != null && !executor.isShutdown()) {
            executor.shutdown();
        }
    }
    
    @Override
    public void onBackPressed() {
        super.onBackPressed();
        finish();
    }
}