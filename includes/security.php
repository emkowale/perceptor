<?php
if (!defined('ABSPATH')) exit;

function perceptor_can_manage(){
    return current_user_can('manage_options');
}

function perceptor_require_nonce(){
    if (empty($_POST['nonce']) || !wp_verify_nonce($_POST['nonce'], 'perceptor_nonce')) {
        wp_send_json_error(['message'=>'Bad nonce'], 403);
    }
}

function perceptor_option($key, $default=null){
    $opts = get_option('perceptor_settings', []);
    return isset($opts[$key]) ? $opts[$key] : $default;
}
