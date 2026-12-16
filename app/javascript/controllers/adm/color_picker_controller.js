import { Controller } from '@hotwired/stimulus';
import Pickr from '@simonwep/pickr';
import { getBrandColor } from '../../lib/map_adapters/map_utils';

export default class extends Controller {
  static targets = [ 'picker', 'colorInput', 'value' ];
  static values = { autoSubmit: Boolean };

  connect() {
    this.initialValue = this.colorInputTarget.value;

    this.pickr = new Pickr({
      el: this.pickerTarget,
      container: 'body',
      theme: 'nano',
      lockOpacity: true,
      comparison: false,
      default: this.colorInputTarget.value || getBrandColor(),
      position: 'bottom-end',
      components: {
        palette: true,
        preview: true,
        hue: true,
        interaction: {
          hex: true,
          input: true
        }
      }
    });

    this.pickr.on('change', (color, source, instance) => {
      const hexColor = color.toHEXA().toString();
      this.colorInputTarget.value = hexColor;
      this.showValue(hexColor);
    });

    // Opt-in: forms that save a single colour submit as soon as the picker
    // closes with a new value; all other forms keep their own save button.
    this.pickr.on('hide', () => {
      if (!this.autoSubmitValue) return;
      if (this.colorInputTarget.value === this.initialValue) return;

      this.initialValue = this.colorInputTarget.value;
      this.element.requestSubmit();
    });
  }

  showValue(hexColor) {
    if (!this.hasValueTarget) return;

    this.valueTarget.textContent = hexColor.toUpperCase();
  }
}
