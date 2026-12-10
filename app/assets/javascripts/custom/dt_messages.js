(function() {
  "use strict";

  // The notifications of a phase in the new design (Projekts::ProjektNotifications::LogComponent).
  // The older ones open without this script. A text in a closed block has no height, so
  // where it ends is measured once the block is open ("Weiterlesen", custom/dt_voices.js).
  // "toggle" does not bubble: it is caught on its way down.
  document.addEventListener("toggle", function(event) {
    var block = event.target;

    if (block.classList && block.classList.contains("js-dt-messages-older") && block.open) {
      App.DtVoices.refresh();
    }
  }, true);
}).call(this);
