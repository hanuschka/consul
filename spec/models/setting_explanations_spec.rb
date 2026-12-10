require "rails_helper"

# Every setting an admin can see in /adm explains itself: what it does, where
# that shows and when to use it. A title without such an explanation fails here.
describe "Explanations of the /adm settings" do
  minimum_length = 300

  def plain_length(text)
    CGI.unescapeHTML(ActionView::Base.full_sanitizer.sanitize(text.to_s)).squish.length
  end

  def too_short(title_keys, minimum_length)
    title_keys.filter_map do |title_key|
      next if !I18n.t(title_key, locale: :de, default: nil).is_a?(String)

      length = plain_length(I18n.t("#{title_key}_description", locale: :de, default: ""))
      "#{title_key} (#{length})" if length < minimum_length
    end
  end

  def failure_message(short, minimum_length)
    ["Explanations under #{minimum_length} characters:", *short].join("\n")
  end

  it "explains every global setting that has a German title" do
    title_keys = Setting.defaults.keys.map { |key| "setting.#{key}" }

    short = too_short(title_keys, minimum_length)

    expect(short).to be_empty, failure_message(short, minimum_length)
  end

  it "explains every phase setting that has a German title" do
    title_keys = ProjektPhaseSetting.defaults.flat_map do |phase_class, settings|
      phase_name = phase_class.demodulize.underscore
      settings.keys.map { |key| "projekt_phase_setting.#{phase_name}.#{key}" }
    end

    short = too_short(title_keys, minimum_length)

    expect(short).to be_empty, failure_message(short, minimum_length)
  end
end
