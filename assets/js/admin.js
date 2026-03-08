(function($){
    function modal(on){ $('#perceptor-modal').css('display', on?'flex':'none'); }

    $(document).on('click', '.perceptor-capture', function(e){
        e.preventDefault();
        var $card = $(this).closest('.perceptor-card');
        var seconds = parseInt($card.find('.perceptor-seconds').val(),10) || 20;
        var cam = $(this).data('camera');
        modal(true);
        $.post(PerceptorCFG.ajax, {
            action: 'perceptor_capture',
            nonce: PerceptorCFG.nonce,
            camera_id: cam,
            seconds: seconds
        }).done(function(resp){
            // keep spinner up for a moment; ccPi will upload async
            setTimeout(function(){ modal(false); location.reload(); }, 1200);
        }).fail(function(xhr){
            modal(false);
            alert('Capture failed: '+ (xhr.responseJSON && xhr.responseJSON.data && xhr.responseJSON.data.message ? xhr.responseJSON.data.message : 'Unknown error'));
        });
    });

    $('#perceptor-clear-captures').on('click', function(){
        if (!confirm('Delete all Perceptor captures from Media Library?')) return;
        $.post(PerceptorCFG.ajax, {action:'perceptor_clear_captures', nonce:PerceptorCFG.nonce})
         .done(function(resp){ alert('Deleted '+(resp.data && resp.data.deleted || 0)+' captures.'); location.reload(); })
         .fail(function(){ alert('Failed to clear captures.'); });
    });
})(jQuery);