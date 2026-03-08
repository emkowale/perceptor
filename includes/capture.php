<?php
if (!defined('ABSPATH')) exit;

// Admin-initiated capture -> call ccPi capture endpoint
add_action('wp_ajax_perceptor_capture', function(){
    if (!perceptor_can_manage()) wp_send_json_error(['message'=>'forbidden'], 403);
    if (empty($_POST['nonce']) || !wp_verify_nonce($_POST['nonce'], 'perceptor_nonce')) wp_send_json_error(['message'=>'bad nonce'], 403);

    $camera_id = sanitize_text_field($_POST['camera_id'] ?? '');
    $seconds = max(1, intval($_POST['seconds'] ?? perceptor_option('default_seconds', 20)));
    $ccpi = rtrim(perceptor_option('ccpi_url',''), '/');
    $key = perceptor_option('api_key','');

    if (!$camera_id || !$ccpi || !$key){
        wp_send_json_error(['message'=>'Missing camera_id/ccpi_url/api_key. Configure Settings.'], 400);
    }

    $url = $ccpi . '/capture';
    $args = [
        'headers'=>['X-Perceptor-Key'=>$key],
        'timeout'=> 60,
        'body'=>[
            'camera_id'=>$camera_id,
            'seconds'=>$seconds,
            'callback'=> rest_url('perceptor/v1/upload')
        ]
    ];
    $res = wp_remote_post($url, $args);
    if (is_wp_error($res)) wp_send_json_error(['message'=>$res->get_error_message()], 500);
    $code = wp_remote_retrieve_response_code($res);
    $body = wp_remote_retrieve_body($res);
    if ($code < 200 || $code >= 300){
        wp_send_json_error(['message'=>'ccPi error: '.$code.' '.$body], 500);
    }
    wp_send_json_success(['message'=>'Capture started','seconds'=>$seconds]);
});

// Clear captures
add_action('wp_ajax_perceptor_clear_captures', function(){
    if (!perceptor_can_manage()) wp_send_json_error(['message'=>'forbidden'], 403);
    if (empty($_POST['nonce']) || !wp_verify_nonce($_POST['nonce'], 'perceptor_nonce')) wp_send_json_error(['message'=>'bad nonce'], 403);
    $q = new WP_Query([
        'post_type'=>'attachment',
        'posts_per_page'=>-1,
        'meta_key'=>'_perceptor_is_capture',
        'meta_value'=>1,
        'fields'=>'ids'
    ]);
    $deleted = 0;
    foreach ($q->posts as $aid){
        if (wp_delete_attachment($aid, true)) $deleted++;
    }
    wp_send_json_success(['deleted'=>$deleted]);
});
