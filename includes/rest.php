<?php
if (!defined('ABSPATH')) exit;

// Stores last ping + camera statuses in option 'perceptor_health'
// Structure: ['last_ccpi'=>timestamp, 'cameras'=> ['front_door'=>['online'=>1,'ts'=>...], ...]]

add_action('rest_api_init', function(){
    register_rest_route('perceptor/v1', '/ping', [
        'methods'=>'POST',
        'permission_callback'=>'perceptor_rest_auth',
        'callback'=>'perceptor_rest_ping'
    ]);
    register_rest_route('perceptor/v1', '/upload', [
        'methods'=>'POST',
        'permission_callback'=>'perceptor_rest_auth',
        'callback'=>'perceptor_rest_upload'
    ]);
});

function perceptor_rest_auth($request){
    $key = perceptor_option('api_key', '');
    $hdr = $request->get_header('x-perceptor-key');
    if (!$key || !$hdr) return new WP_Error('forbidden', 'No auth', ['status'=>403]);
    if (!hash_equals($key, $hdr)) return new WP_Error('forbidden', 'Bad key', ['status'=>403]);
    return true;
}

function perceptor_rest_ping($request){
    $body = $request->get_json_params();
    $health = get_option('perceptor_health', ['last_ccpi'=>0,'cameras'=>[]]);
    $health['last_ccpi'] = time();
    if (!empty($body['cameras']) && is_array($body['cameras'])){
        foreach ($body['cameras'] as $cam){
            $id = sanitize_text_field($cam['id'] ?? '');
            if (!$id) continue;
            $online = !empty($cam['online']) ? 1 : 0;
            $health['cameras'][$id] = ['online'=>$online, 'ts'=>time()];
        }
    }
    update_option('perceptor_health', $health, false);
    return rest_ensure_response(['ok'=>true]);
}

function perceptor_rest_upload($request){
    // Expected form-data: file, camera_id, captured_at (iso/epoch), filename(optional)
    if (empty($_FILES['file'])) return new WP_Error('bad_request','No file', ['status'=>400]);
    require_once ABSPATH . 'wp-admin/includes/file.php';
    require_once ABSPATH . 'wp-admin/includes/media.php';
    require_once ABSPATH . 'wp-admin/includes/image.php';

    $camera_id = sanitize_text_field($request->get_param('camera_id'));
    $captured_at = sanitize_text_field($request->get_param('captured_at'));
    $name = sanitize_file_name($request->get_param('filename'));

    $file = $_FILES['file'];
    if (!$name && !empty($file['name'])) $name = sanitize_file_name($file['name']);

    $overrides = ['test_form'=>false];
    $moved = wp_handle_upload($file, $overrides);
    if (isset($moved['error'])){
        return new WP_Error('upload_error', $moved['error'], ['status'=>400]);
    }

    $attachment = [
        'post_mime_type' => $moved['type'],
        'post_title'     => ($camera_id ? $camera_id.' ' : '') . ($captured_at ? $captured_at : current_time('mysql')),
        'post_content'   => '',
        'post_status'    => 'inherit'
    ];
    $attach_id = wp_insert_attachment($attachment, $moved['file']);
    $attach_data = wp_generate_attachment_metadata($attach_id, $moved['file']);
    wp_update_attachment_metadata($attach_id, $attach_data);

    update_post_meta($attach_id, '_perceptor_is_capture', 1);
    if ($camera_id) update_post_meta($attach_id, '_perceptor_camera_id', $camera_id);
    if ($captured_at) update_post_meta($attach_id, '_perceptor_captured_at', $captured_at);

    return rest_ensure_response([
        'ok'=>true,
        'attachment_id'=>$attach_id,
        'url'=> wp_get_attachment_url($attach_id)
    ]);
}
