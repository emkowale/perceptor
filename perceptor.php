<?php
/*
 * Plugin Name: Perceptor
 * Version: 0.2.2
 * Last Updated: 2026-03-08 17:27:37 EDT
 * Description: Coordinates with ccPi to capture short camera clips and store them in the Media Library. Includes Dashboard with health lights, capture controls, and Settings.
 * Author: Eric Kowalewski
 */

if (!defined('ABSPATH')) exit;



define('PERCEPTOR_VERSION', '0.2.2');
define('PERCEPTOR_DIR', plugin_dir_path(__FILE__));
define('PERCEPTOR_URL', plugin_dir_url(__FILE__));

require_once PERCEPTOR_DIR.'includes/security.php';
require_once PERCEPTOR_DIR.'includes/cameras.php';
require_once PERCEPTOR_DIR.'includes/settings.php';
require_once PERCEPTOR_DIR.'includes/rest.php';
require_once PERCEPTOR_DIR.'includes/admin.php';
require_once PERCEPTOR_DIR.'includes/capture.php';

// Assets
add_action('admin_enqueue_scripts', function($hook){
    if (strpos($hook, 'perceptor') !== false) {
        wp_enqueue_style('perceptor-admin', PERCEPTOR_URL.'assets/css/admin.css', [], PERCEPTOR_VERSION);
        wp_enqueue_script('perceptor-admin', PERCEPTOR_URL.'assets/js/admin.js', ['jquery'], PERCEPTOR_VERSION, true);
        wp_localize_script('perceptor-admin', 'PerceptorCFG', [
            'ajax' => admin_url('admin-ajax.php'),
            'nonce' => wp_create_nonce('perceptor_nonce')
        ]);
    }
});

register_activation_hook(__FILE__, function(){
    perceptor_register_camera_cpt();
    flush_rewrite_rules();
});
register_deactivation_hook(__FILE__, function(){
    flush_rewrite_rules();
});
