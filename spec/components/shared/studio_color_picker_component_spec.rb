require "rails_helper"

describe Shared::StudioColorPickerComponent do
  def relative_luminance(hex)
    channels = hex.delete("#").scan(/../).map do |pair|
      channel = pair.to_i(16) / 255.0
      channel <= 0.03928 ? channel / 12.92 : ((channel + 0.055) / 1.055)**2.4
    end

    (0.2126 * channels[0]) + (0.7152 * channels[1]) + (0.0722 * channels[2])
  end

  def contrast_with_white(hex)
    1.05 / (relative_luminance(hex) + 0.05)
  end

  let(:fixed_colors) { Shared::StudioColorPickerComponent::PRESET_COLORS.values.grep(/\A#\h{6}\z/) }

  it "offers the colour of the client first and the ink of the platform as the dark shade" do
    render_inline Shared::StudioColorPickerComponent.new(label: "Farbe")

    offered = rendered_content.scan(/data-color="([^"]+)"/).flatten

    expect(offered.first).to eq "var(--brand-color, #1779ba)"
    expect(offered).to include "#1b1f24"
  end

  it "no longer offers the fixed dark blue of the old templates" do
    render_inline Shared::StudioColorPickerComponent.new(label: "Farbe")

    expect(rendered_content).to include "#1b1f24"
    expect(rendered_content).not_to include "#1a2e44"
    expect(Shared::StudioColorPickerComponent::PRESET_COLORS.values).not_to include "#1a2e44"
  end

  it "names every preset in German and English" do
    Shared::StudioColorPickerComponent::PRESET_COLORS.each_key do |color_key|
      %i[de en].each do |locale|
        key = "custom.projekts.page.studio_color_picker.colors.#{color_key}"

        expect(I18n.exists?(key, locale)).to be true
      end
    end
  end

  it "keeps white text readable on every fixed preset" do
    expect(fixed_colors).not_to be_empty

    fixed_colors.each do |color|
      expect(contrast_with_white(color)).to be >= 4.5, "#{color} carries white text below 4.5:1"
    end
  end
end
