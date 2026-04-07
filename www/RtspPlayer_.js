var exec = require('cordova/exec');

/**
 * RTSP Player Plugin for Cordova
 * Uses ExoPlayer Media3 with RTSP support on Android
 * 
 * Features:
 * - Dual camera support (front/rear)
 * - Built-in UI controls for photo, record, orientation
 * - Camera switching
 * - Recording indicator
 * - Direct photo capture via dashcam API
 * - Direct recording start/stop via dashcam API
 * - Portrait/Landscape toggle
 * 
 * Version: 2.1.0
 */
var RtspPlayer = {
    
    /**
     * Action callback handler - set by playWithControls
     */
    _actionCallback: null,
    
    /**
     * Play an RTSP stream with full UI controls
     * This is the recommended method for dashcam apps
     * 
     * @param {object} options - Configuration options
     * @param {string} options.frontUrl - RTSP URL for front camera
     * @param {string} options.rearUrl - RTSP URL for rear camera (optional)
     * @param {string} options.initialCamera - Which camera to start with: "front" or "rear" (default: "front")
     * @param {string} options.title - Title to display (default: "Live Stream")
     * @param {string} options.apiBaseUrl - Base URL for dashcam API (default: "http://192.168.0.1")
     * @param {function} options.onPhoto - Callback when photo button pressed
     * @param {function} options.onPhotoSuccess - Callback when photo saved successfully
     * @param {function} options.onPhotoFailed - Callback when photo failed
     * @param {function} options.onRecordStart - Callback when recording starts
     * @param {function} options.onRecordStop - Callback when recording stops
     * @param {function} options.onRecordSuccess - Callback when recording command succeeded
     * @param {function} options.onRecordFailed - Callback when recording command failed
     * @param {function} options.onCameraSwitch - Callback when camera switched, receives {camera: "front"|"rear"}
     * @param {function} options.onOrientationChange - Callback when orientation changed, receives {isLandscape: boolean}
     * @param {function} success - Success callback for player status (STARTING, PLAYING, CLOSED)
     * @param {function} error - Error callback
     * 
     * @example
     * RtspPlayer.playWithControls({
     *     frontUrl: 'rtsp://192.168.0.1:554/livestream/1',
     *     rearUrl: 'rtsp://192.168.0.1:554/livestream/2',
     *     apiBaseUrl: 'http://192.168.0.1',
     *     title: 'DashCam Live',
     *     onPhotoSuccess: function() { console.log('Photo saved!'); },
     *     onRecordStart: function() { console.log('Recording started'); },
     *     onRecordStop: function() { console.log('Recording stopped'); },
     *     onRecordSuccess: function() { console.log('Recording command succeeded'); },
     *     onRecordFailed: function() { console.log('Recording command failed'); },
     *     onCameraSwitch: function(data) { console.log('Camera:', data.camera); },
     *     onOrientationChange: function(data) { console.log('Landscape:', data.isLandscape); }
     * }, 
     * function(status) { console.log('Status:', status); },
     * function(error) { console.error('Error:', error); });
     */
    playWithControls: function(options, success, error) {
        options = options || {};
        
        // Store action callbacks
        this._actionCallback = {
            onPhoto: options.onPhoto || function() {},
            onPhotoSuccess: options.onPhotoSuccess || function() {},
            onPhotoFailed: options.onPhotoFailed || function() {},
            onRecordStart: options.onRecordStart || function() {},
            onRecordStop: options.onRecordStop || function() {},
            onRecordSuccess: options.onRecordSuccess || function() {},
            onRecordFailed: options.onRecordFailed || function() {},
            onCameraSwitch: options.onCameraSwitch || function() {},
            onOrientationChange: options.onOrientationChange || function() {}
        };
        
        // Set up action callback listener
        var self = this;
        exec(
            function(result) {
                self._handleAction(result);
            },
            function(err) {
                console.error('Action callback error:', err);
            },
            'RtspPlayer',
            'setActionCallback',
            []
        );
        
        // Prepare options for native
        var nativeOptions = {
            frontUrl: options.frontUrl || '',
            rearUrl: options.rearUrl || '',
            initialCamera: options.initialCamera || 'front',
            title: options.title || 'Live Stream',
            apiBaseUrl: options.apiBaseUrl || 'http://192.168.0.1'
        };
        
        exec(success, error, 'RtspPlayer', 'playWithControls', [nativeOptions]);
    },
    
    /**
     * Handle action from native UI
     * @private
     */
    _handleAction: function(result) {
        if (!result || !result.action) return;
        
        var action = result.action;
        var camera = result.camera;
        var isLandscape = result.isLandscape;
        
        console.log('[RtspPlayer] Action received:', action, 'camera:', camera);
        
        switch (action) {
            case 'PHOTO':
                if (this._actionCallback.onPhoto) {
                    this._actionCallback.onPhoto();
                }
                break;
                
            case 'PHOTO_SUCCESS':
                if (this._actionCallback.onPhotoSuccess) {
                    this._actionCallback.onPhotoSuccess();
                }
                break;
                
            case 'PHOTO_FAILED':
                if (this._actionCallback.onPhotoFailed) {
                    this._actionCallback.onPhotoFailed();
                }
                break;
                
            case 'RECORD_START':
                if (this._actionCallback.onRecordStart) {
                    this._actionCallback.onRecordStart();
                }
                break;
                
            case 'RECORD_STOP':
                if (this._actionCallback.onRecordStop) {
                    this._actionCallback.onRecordStop();
                }
                break;
                
            case 'RECORD_SUCCESS':
                if (this._actionCallback.onRecordSuccess) {
                    this._actionCallback.onRecordSuccess();
                }
                break;
                
            case 'RECORD_FAILED':
                if (this._actionCallback.onRecordFailed) {
                    this._actionCallback.onRecordFailed();
                }
                break;
                
            case 'CAMERA_SWITCHED':
                if (this._actionCallback.onCameraSwitch) {
                    this._actionCallback.onCameraSwitch({ camera: camera });
                }
                break;
                
            case 'ORIENTATION_CHANGED':
                if (this._actionCallback.onOrientationChange) {
                    this._actionCallback.onOrientationChange({ isLandscape: isLandscape });
                }
                break;
        }
    },
    
    /**
     * Play an RTSP stream in fullscreen (legacy method)
     * Use playWithControls for dashcam apps
     * 
     * @param {string} url - RTSP URL to play
     * @param {object|function} options - Optional config or success callback
     * @param {function} success - Success callback
     * @param {function} error - Error callback
     */
    play: function(url, options, success, error) {
        // Handle case where options is omitted
        if (typeof options === 'function') {
            error = success;
            success = options;
            options = {};
        }
        
        options = options || {};
        
        var args = [
            url,
            options.title || ''
        ];
        
        exec(success, error, 'RtspPlayer', 'play', args);
    },
    
    /**
     * Stop the current playback and close the player activity
     * 
     * @param {function} success - Success callback
     * @param {function} error - Error callback
     */
    stop: function(success, error) {
        exec(success, error, 'RtspPlayer', 'stop', []);
    }
};

module.exports = RtspPlayer;