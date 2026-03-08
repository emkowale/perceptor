<?php
if (!defined('ABSPATH')) exit;

add_action('admin_menu', function(){
    add_menu_page(
        'Perceptor',
        'Perceptor',
        'manage_options',
        'perceptor',
        'perceptor_dashboard_page',
        'dashicons-camera', // menu icon
        56
    );
    add_submenu_page('perceptor', 'Dashboard', 'Dashboard', 'manage_options', 'perceptor', 'perceptor_dashboard_page');
    add_submenu_page('perceptor', 'Settings', 'Settings', 'manage_options', 'perceptor_settings', 'perceptor_settings_page');
});

function perceptor_dashboard_page(){
    if (!perceptor_can_manage()) return;
    $opts = get_option('perceptor_settings', []);
    $health = get_option('perceptor_health', ['last_ccpi'=>0,'cameras'=>[]]);
    $ccpi_up = (time() - intval($health['last_ccpi'])) < 35; // 35s since last ping
    $default_seconds = intval($opts['default_seconds'] ?? 20);

    echo '<div class="wrap perceptor-wrap"><h1>Perceptor Dashboard</h1>';
    // Status row
    echo '<div class="perceptor-status"><div class="status-item"><span class="dot '.($ccpi_up?'green':'red').'"></span><strong>ccPi</strong> '.($ccpi_up?'Online':'Offline').'</div>';

    // camera statuses
    $cams = get_posts(['post_type'=>'perceptor_camera','numberposts'=>-1,'orderby'=>'title','order'=>'ASC']);
    foreach ($cams as $c){
        $cid = get_post_meta($c->ID, '_perceptor_camera_id', true);
        $online = !empty($health['cameras'][$cid]['online']);
        echo '<div class="status-item"><span class="dot '.($online?'green':'red').'"></span>'.esc_html($c->post_title).'</div>';
    }
    echo '</div>'; // status

    // Controls
    echo '<h2>Capture Controls</h2>';
    echo '<p>Enter seconds (default) and click capture for a camera. A modal spinner shows while ccPi records and uploads back here. Clips appear below.</p>';
    echo '<div class="perceptor-controls">';
    foreach ($cams as $c){
        $cid = get_post_meta($c->ID, '_perceptor_camera_id', true);
        $prev = get_post_meta($c->ID, '_perceptor_preview_url', true);
        echo '<div class="perceptor-card">';
        echo '<div class="perceptor-card-head"><strong>'.esc_html($c->post_title).'</strong><code>'.esc_html($cid).'</code></div>';
        if ($prev){
            if (preg_match('/\.m3u8($|\?)/', $prev)){
                echo '<video class="preview" muted playsinline controls src="'.esc_url($prev).'"></video>';
            } else {
                echo '<img class="preview" src="'.esc_url($prev).'" onerror="this.style.display=\'none\'">';
            }
        }
        echo '<div class="perceptor-card-controls">';
        echo '<label>Seconds <input type="number" class="perceptor-seconds" min="1" step="1" value="'.$default_seconds.'"></label> ';
        echo '<button class="button button-primary perceptor-capture" data-camera="'.esc_attr($cid).'">Capture</button>';
        echo '</div></div>';
    }
    echo '</div>'; // controls

    // Captures list
    echo '<h2>Recent Captures</h2>';
    $q = new WP_Query([
        'post_type'=>'attachment',
        'posts_per_page'=>20,
        'meta_key'=>'_perceptor_is_capture',
        'meta_value'=>1,
        'orderby'=>'date',
        'order'=>'DESC'
    ]);
    if ($q->have_posts()){
        echo '<table class="widefat striped perceptor-captures"><thead><tr><th>Title</th><th>Preview</th><th>Play</th><th>Download</th></tr></thead><tbody>';
        foreach ($q->posts as $p){
            $url = wp_get_attachment_url($p->ID);
            $title = get_the_title($p->ID);
            $play = '<a class="button" href="'.$url.'" target="_blank">Open</a>';
            $dl = '<a class="button" href="'.$url.'" download>Download</a>';
            $prev = '';
            if (strpos($p->post_mime_type, 'video/') === 0){
                $prev = '<video class="thumb" src="'.$url.'" controls></video>';
            } elseif (strpos($p->post_mime_type, 'image/') === 0){
                $prev = '<img class="thumb" src="'.$url.'">';
            }
            echo '<tr><td>'.esc_html($title).'</td><td>'.$prev.'</td><td>'.$play.'</td><td>'.$dl.'</td></tr>';
        }
        echo '</tbody></table>';
    } else {
        echo '<p>No captures yet.</p>';
    }

    // Modal spinner
    echo '<div id="perceptor-modal" class="perceptor-modal" style="display:none"><div class="modal-content"><div class="spinner"></div><p>Capturing… please wait.</p></div></div>';

    echo '</div>';
}

function perceptor_settings_page(){
    if (!perceptor_can_manage()) return;
    echo '<div class="wrap"><h1>Perceptor Settings</h1>';
    echo '<form method="post" action="options.php">';
    settings_fields('perceptor_settings_group');
    do_settings_sections('perceptor_settings');
    submit_button();
    echo '</form>';
    echo '<p class="description">Tip: Configure ccPi to POST to <code>'.esc_html(rest_url('perceptor/v1/ping')).'</code> every 10–20s and to upload captures to <code>'.esc_html(rest_url('perceptor/v1/upload')).'</code>.</p>';
    echo '</div>';
}
