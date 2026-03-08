<?php
if (!defined('ABSPATH')) exit;

function perceptor_register_camera_cpt(){
    register_post_type('perceptor_camera', [
        'labels' => [
            'name' => 'Perceptor Cameras',
            'singular_name' => 'Perceptor Camera',
            'add_new_item' => 'Add New Camera',
            'edit_item' => 'Edit Camera',
            'menu_name' => 'Cameras'
        ],
        'public' => false,
        'show_ui' => true,
        'show_in_menu' => 'perceptor',
        'supports' => ['title'],
        'menu_position' => 56
    ]);
}
add_action('init', 'perceptor_register_camera_cpt');

add_action('add_meta_boxes', function(){
    add_meta_box('perceptor_cam_meta', 'Camera Details', 'perceptor_cam_meta', 'perceptor_camera', 'normal', 'default');
});
function perceptor_cam_meta($post){
    $id = get_post_meta($post->ID, '_perceptor_camera_id', true);
    $preview = get_post_meta($post->ID, '_perceptor_preview_url', true);
    wp_nonce_field('perceptor_cam_save', 'perceptor_cam_nonce');
    echo '<p><label>Camera ID (as ccPi knows it)</label><br/><input type="text" name="perceptor_camera_id" style="width:100%" value="'.esc_attr($id).'" placeholder="front_door"></p>';
    echo '<p><label>Optional Live Preview URL (JPEG/MJPEG/PNG or HLS m3u8)</label><br/><input type="text" name="perceptor_preview_url" style="width:100%" value="'.esc_attr($preview).'" placeholder="http://ccpi.local/snapshot/front_door.jpg"></p>';
}
add_action('save_post_perceptor_camera', function($post_id){
    if (!isset($_POST['perceptor_cam_nonce']) || !wp_verify_nonce($_POST['perceptor_cam_nonce'], 'perceptor_cam_save')) return;
    if (defined('DOING_AUTOSAVE') && DOING_AUTOSAVE) return;
    if (!current_user_can('edit_post', $post_id)) return;
    update_post_meta($post_id, '_perceptor_camera_id', sanitize_text_field($_POST['perceptor_camera_id'] ?? ''));
    update_post_meta($post_id, '_perceptor_preview_url', esc_url_raw($_POST['perceptor_preview_url'] ?? ''));
});
