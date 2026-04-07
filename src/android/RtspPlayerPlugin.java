package com.cordova.rtspplayer;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.Build;
import android.util.Log;

import org.apache.cordova.CallbackContext;
import org.apache.cordova.CordovaPlugin;
import org.apache.cordova.PluginResult;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Cordova Plugin for playing RTSP streams using ExoPlayer Media3
 * with full UI controls for dashcam functionality
 */
public class RtspPlayerPlugin extends CordovaPlugin {
    
    private static final String TAG = "RtspPlayerPlugin";
    private static final int REQUEST_CODE_PLAYER = 1001;
    
    private CallbackContext statusCallbackContext;
    private CallbackContext actionCallbackContext;
    
    private BroadcastReceiver actionReceiver;
    private BroadcastReceiver statusReceiver;
    private boolean receiversRegistered = false;
    
    @Override
    protected void pluginInitialize() {
        super.pluginInitialize();
        registerReceivers();
    }
    
    private void registerReceivers() {
        if (receiversRegistered) return;
        
        Context context = cordova.getActivity();
        
        // Action receiver (photo, record, camera switch, orientation)
        actionReceiver = new BroadcastReceiver() {
            @Override
            public void onReceive(Context context, Intent intent) {
                String action = intent.getStringExtra(RtspPlayerActivity.EXTRA_ACTION);
                String camera = intent.getStringExtra(RtspPlayerActivity.EXTRA_CAMERA);
                boolean isLandscape = intent.getBooleanExtra("isLandscape", false);
                
                if (actionCallbackContext != null && action != null) {
                    try {
                        JSONObject result = new JSONObject();
                        result.put("action", action);
                        result.put("camera", camera);
                        result.put("isLandscape", isLandscape);
                        
                        PluginResult pluginResult = new PluginResult(PluginResult.Status.OK, result);
                        pluginResult.setKeepCallback(true);
                        actionCallbackContext.sendPluginResult(pluginResult);
                    } catch (JSONException e) {
                        Log.e(TAG, "Error creating action result", e);
                    }
                }
            }
        };
        
        // Status receiver (playing, buffering, etc)
        statusReceiver = new BroadcastReceiver() {
            @Override
            public void onReceive(Context context, Intent intent) {
                String status = intent.getStringExtra("status");
                
                if (statusCallbackContext != null && status != null) {
                    PluginResult pluginResult = new PluginResult(PluginResult.Status.OK, status);
                    pluginResult.setKeepCallback(true);
                    statusCallbackContext.sendPluginResult(pluginResult);
                }
            }
        };
        
        IntentFilter actionFilter = new IntentFilter("com.cordova.rtspplayer.ACTION");
        IntentFilter statusFilter = new IntentFilter("com.cordova.rtspplayer.STATUS");
        
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.registerReceiver(actionReceiver, actionFilter, Context.RECEIVER_NOT_EXPORTED);
            context.registerReceiver(statusReceiver, statusFilter, Context.RECEIVER_NOT_EXPORTED);
        } else {
            context.registerReceiver(actionReceiver, actionFilter);
            context.registerReceiver(statusReceiver, statusFilter);
        }
        
        receiversRegistered = true;
    }
    
    @Override
    public boolean execute(String action, JSONArray args, CallbackContext callbackContext) throws JSONException {
        
        if ("play".equals(action)) {
            // Legacy simple play - single URL
            String url = args.getString(0);
            String title = args.optString(1, "");
            
            this.playSimple(url, title, callbackContext);
            return true;
        }
        else if ("playWithControls".equals(action)) {
            // New method with full controls
            JSONObject options = args.getJSONObject(0);
            this.playWithControls(options, callbackContext);
            return true;
        }
        else if ("setActionCallback".equals(action)) {
            // Set callback for UI actions
            this.actionCallbackContext = callbackContext;
            
            // Keep callback alive
            PluginResult result = new PluginResult(PluginResult.Status.NO_RESULT);
            result.setKeepCallback(true);
            callbackContext.sendPluginResult(result);
            return true;
        }
        else if ("stop".equals(action)) {
            this.stopPlayer(callbackContext);
            return true;
        }
        
        return false;
    }
    
    /**
     * Simple play - legacy method for backward compatibility
     */
    private void playSimple(String url, String title, CallbackContext callbackContext) {
        if (url == null || url.isEmpty()) {
            callbackContext.error("URL is required");
            return;
        }
        
        if (!url.toLowerCase().startsWith("rtsp://")) {
            callbackContext.error("Invalid URL: must start with rtsp://");
            return;
        }
        
        Log.d(TAG, "Playing RTSP stream (simple): " + url);
        
        this.statusCallbackContext = callbackContext;
        
        Intent intent = new Intent(cordova.getActivity(), RtspPlayerActivity.class);
        intent.putExtra(RtspPlayerActivity.EXTRA_FRONT_URL, url);
        intent.putExtra(RtspPlayerActivity.EXTRA_TITLE, title);
        intent.putExtra(RtspPlayerActivity.EXTRA_INITIAL_CAMERA, "front");
        
        cordova.startActivityForResult(this, intent, REQUEST_CODE_PLAYER);
        
        // Send initial status
        PluginResult result = new PluginResult(PluginResult.Status.OK, "STARTING");
        result.setKeepCallback(true);
        callbackContext.sendPluginResult(result);
    }
    
    /**
     * Play with full controls - new method for dashcam
     */
    private void playWithControls(JSONObject options, CallbackContext callbackContext) {
        try {
            String frontUrl = options.optString("frontUrl", null);
            String rearUrl = options.optString("rearUrl", null);
            String initialCamera = options.optString("initialCamera", "front");
            String title = options.optString("title", "Live Stream");
            String apiBaseUrl = options.optString("apiBaseUrl", "http://192.168.0.1");
            
            if (frontUrl == null && rearUrl == null) {
                callbackContext.error("At least frontUrl or rearUrl is required");
                return;
            }
            
            // If only rear URL provided, switch initial camera
            if (frontUrl == null && rearUrl != null) {
                frontUrl = rearUrl;
                initialCamera = "rear";
            }
            
            Log.d(TAG, "Playing RTSP stream with controls - Front: " + frontUrl + ", Rear: " + rearUrl);
            
            this.statusCallbackContext = callbackContext;
            
            Intent intent = new Intent(cordova.getActivity(), RtspPlayerActivity.class);
            intent.putExtra(RtspPlayerActivity.EXTRA_FRONT_URL, frontUrl);
            intent.putExtra(RtspPlayerActivity.EXTRA_REAR_URL, rearUrl);
            intent.putExtra(RtspPlayerActivity.EXTRA_INITIAL_CAMERA, initialCamera);
            intent.putExtra(RtspPlayerActivity.EXTRA_TITLE, title);
            intent.putExtra(RtspPlayerActivity.EXTRA_API_BASE_URL, apiBaseUrl);
            
            cordova.startActivityForResult(this, intent, REQUEST_CODE_PLAYER);
            
            // Send initial status
            PluginResult result = new PluginResult(PluginResult.Status.OK, "STARTING");
            result.setKeepCallback(true);
            callbackContext.sendPluginResult(result);
            
        } catch (Exception e) {
            Log.e(TAG, "Error starting player", e);
            callbackContext.error("Error: " + e.getMessage());
        }
    }
    
    /**
     * Stop the player by sending a broadcast
     */
    private void stopPlayer(CallbackContext callbackContext) {
        Intent intent = new Intent(RtspPlayerActivity.ACTION_STOP);
        cordova.getActivity().sendBroadcast(intent);
        callbackContext.success("STOPPED");
    }
    
    @Override
    public void onActivityResult(int requestCode, int resultCode, Intent intent) {
        super.onActivityResult(requestCode, resultCode, intent);
        
        if (requestCode == REQUEST_CODE_PLAYER && statusCallbackContext != null) {
            String errorMessage = null;
            if (intent != null) {
                errorMessage = intent.getStringExtra(RtspPlayerActivity.EXTRA_ERROR);
            }
            
            if (errorMessage != null) {
                statusCallbackContext.error(errorMessage);
            } else {
                // Send CLOSED status
                PluginResult result = new PluginResult(PluginResult.Status.OK, "CLOSED");
                result.setKeepCallback(false);
                statusCallbackContext.sendPluginResult(result);
            }
            statusCallbackContext = null;
        }
    }
    
    @Override
    public void onDestroy() {
        super.onDestroy();
        
        if (receiversRegistered) {
            try {
                Context context = cordova.getActivity();
                if (actionReceiver != null) {
                    context.unregisterReceiver(actionReceiver);
                }
                if (statusReceiver != null) {
                    context.unregisterReceiver(statusReceiver);
                }
            } catch (Exception e) {
                Log.e(TAG, "Error unregistering receivers", e);
            }
            receiversRegistered = false;
        }
    }
}
