<?php
if (!defined('ABSPATH')) exit;

function perceptor_register_settings(){
    register_setting('perceptor_settings_group', 'perceptor_settings', [
        'type'=>'array',
        'sanitize_callback'=>'perceptor_sanitize_settings',
        'default'=>[
            'default_seconds'=>20,
            'ccpi_url'=>'http://ccpi.local:8080',
            'api_key'=>'',
        ]
    ]);

    add_settings_section('perceptor_main', 'General', function(){
        echo '<p>Configure ccPi connection and capture defaults.</p>';
    }, 'perceptor_settings');

    add_settings_field('default_seconds', 'Default capture seconds', 'perceptor_field_seconds', 'perceptor_settings', 'perceptor_main');
    add_settings_field('ccpi_url', 'ccPi Base URL', 'perceptor_field_ccpi', 'perceptor_settings', 'perceptor_main');
    add_settings_field('api_key', 'Shared API Key', 'perceptor_field_api', 'perceptor_settings', 'perceptor_main');
    add_settings_field('clear', 'Clear Captures', 'perceptor_field_clear', 'perceptor_settings', 'perceptor_main');
}
add_action('admin_init', 'perceptor_register_settings');

function perceptor_sanitize_settings($in){
    return [
        'default_seconds'=> max(1, intval($in['default_seconds'] ?? 20)),
        'ccpi_url'=> esc_url_raw($in['ccpi_url'] ?? ''),
        'api_key'=> sanitize_text_field($in['api_key'] ?? ''),
    ];
}
function perceptor_field_seconds(){
    $o = get_option('perceptor_settings', []);
    echo '<input type="number" min="1" step="1" name="perceptor_settings[default_seconds]" value="'.esc_attr($o['default_seconds'] ?? 20).'"> seconds';
}
function perceptor_field_ccpi(){
    $o = get_option('perceptor_settings', []);
    echo '<input type="url" style="width:100%" name="perceptor_settings[ccpi_url]" value="'.esc_attr($o['ccpi_url'] ?? '').'" placeholder="http://ccpi.local:8080">';
}
function perceptor_field_api(){
    $o = get_option('perceptor_settings', []);
    echo '<input type="text" style="width:100%" name="perceptor_settings[api_key]" value="'.esc_attr($o['api_key'] ?? '').'" placeholder="shared-secret">';
}
function perceptor_field_clear(){
    echo '<button class="button button-secondary" type="button" id="perceptor-clear-captures">Delete all Perceptor captures</button>';
    echo '<p class="description">Removes media items tagged as Perceptor captures.</p>';
}
