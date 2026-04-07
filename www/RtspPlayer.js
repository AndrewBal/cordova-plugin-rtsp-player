/**
 * RTSP Player Cordova Plugin
 * 
 * Provides RTSP streaming capability for dashcam apps
 * Supports dual-camera (front/rear) switching and dashcam controls
 * 
 * iOS: Uses MobileVLCKit
 * Android: Uses ExoPlayer Media3
 */

var exec = require('cordova/exec');

var RtspPlayer = {
    
    /**
     * Play RTSP stream with full UI controls (recommended for dashcam apps)
     * 
     * @param {Object} options - Configuration options
     * @param {string} options.frontUrl - RTSP URL for front camera (required)
     * @param {string} [options.rearUrl] - RTSP URL for rear camera (optional)
     * @param {string} [options.initialCamera='front'] - Initial camera: 'front' or 'rear'
     * @param {string} [options.title='Live Stream'] - Title shown in player
     * @param {string} [options.apiBaseUrl='http://192.168.0.1'] - Base URL for dashcam API
     * @param {Function} statusCallback - Called with status updates (STARTING, BUFFERING, PLAYING, PAUSED, STOPPED, CLOSED)
     * @param {Function} errorCallback - Called on error
     * 
     * @example
     * RtspPlayer.playWithControls({
     *     frontUrl: 'rtsp://192.168.0.1:554/livestream/1',
     *     rearUrl: 'rtsp://192.168.0.1:554/livestream/2',
     *     title: 'DashCam Live',
     *     apiBaseUrl: 'http://192.168.0.1'
     * }, function(status) {
     *     console.log('Player status:', status);
     * }, function(error) {
     *     console.error('Player error:', error);
     * });
     */
    playWithControls: function(options, statusCallback, errorCallback) {
        if (!options) {
            errorCallback && errorCallback('Options object is required');
            return;
        }
        
        if (!options.frontUrl && !options.rearUrl) {
            errorCallback && errorCallback('At least frontUrl or rearUrl is required');
            return;
        }
        
        // Set defaults
        options.initialCamera = options.initialCamera || 'front';
        options.title = options.title || 'Live Stream';
        options.apiBaseUrl = options.apiBaseUrl || 'http://192.168.0.1';
        
        exec(statusCallback, errorCallback, 'RtspPlayer', 'playWithControls', [options]);
    },
    
    /**
     * Simple play method for single RTSP stream
     * 
     * @param {string} url - RTSP URL to play
     * @param {Function} statusCallback - Called with status updates
     * @param {Function} errorCallback - Called on error
     * @param {string} [title] - Optional title
     * 
     * @example
     * RtspPlayer.play('rtsp://192.168.0.1:554/livestream/1', 
     *     function(status) { console.log(status); },
     *     function(error) { console.error(error); }
     * );
     */
    play: function(url, statusCallback, errorCallback, title) {
        if (!url) {
            errorCallback && errorCallback('URL is required');
            return;
        }
        
        exec(statusCallback, errorCallback, 'RtspPlayer', 'play', [url, title || '']);
    },
    
    /**
     * Stop playback and close player
     * 
     * @param {Function} [successCallback] - Called when stopped
     * @param {Function} [errorCallback] - Called on error
     */
    stop: function(successCallback, errorCallback) {
        exec(successCallback, errorCallback, 'RtspPlayer', 'stop', []);
    },
    
    /**
     * Set callback for action events (photo, recording, camera switch, etc.)
     * 
     * @param {Function} callback - Called with action data
     * @param {string} callback.action - Action type: PHOTO, PHOTO_SUCCESS, PHOTO_FAILED, 
     *                                   RECORD_START, RECORD_STOP, RECORD_SUCCESS, RECORD_FAILED,
     *                                   CAMERA_SWITCHED, ORIENTATION_CHANGED, CLOSED
     * @param {string} callback.camera - Current camera: 'front' or 'rear'
     * @param {boolean} callback.isLandscape - Current orientation
     * 
     * @example
     * RtspPlayer.setActionCallback(function(data) {
     *     console.log('Action:', data.action, 'Camera:', data.camera);
     *     if (data.action === 'PHOTO_SUCCESS') {
     *         // Refresh gallery
     *     }
     * });
     */
    setActionCallback: function(callback) {
        exec(callback, null, 'RtspPlayer', 'setActionCallback', []);
    },
    
    /**
     * Check if streaming libraries are available
     * 
     * @param {Function} callback - Called with availability info
     * @param {boolean} callback.available - True if any streaming library is available
     * @param {boolean} callback.vlc - True if VLCKit is available (iOS)
     * @param {boolean} callback.ffmpeg - True if FFmpegKit is available
     * @param {boolean} callback.avplayer - True if AVPlayer is available (always true on iOS)
     */
    checkAvailability: function(callback) {
        exec(callback, null, 'RtspPlayer', 'checkAvailability', []);
    }
};

module.exports = RtspPlayer;
