require "rails_helper"

describe Adm::AttributeEditorComponent, type: :component, controller: Adm::BaseController do
  let(:admin) { create(:administrator).user }

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(admin)
  end

  around { |example| I18n.with_locale(:de) { example.run } }

  def editor(...)
    Adm::AttributeEditorComponent.new(...)
  end

  def setting(key, value)
    Setting.find_or_create_by!(key: key).tap { |s| s.update_column(:value, value) }
  end

  describe "layout" do
    it "puts a switch beside the explanation" do
      render_inline(editor(setting("process.offers", "active"), :value, :boolean))

      expect(page).to have_css(".kern-col-md-7 .kern-body")
      expect(page).to have_css(".kern-col-md-5 .attribute-form--beside.boolean")
      expect(page).not_to have_css(".attribute-form--below")
    end

    it "puts a select and a colour beside the explanation" do
      render_inline(editor(setting("offers.reminder_interval", "off"), :value, :select,
                                        select_options: %w[off quarterly]))

      expect(page).to have_css(".attribute-form--beside.select")

      render_inline(editor(setting("map.polygon_color", "#003399"), :value, :color))

      expect(page).to have_css(".attribute-form--beside.color")
    end

    it "puts typed values and uploads below the explanation" do
      render_inline(editor(setting("offers.feature_name", "Angebote"), :value, :string))

      expect(page).to have_css(".attribute-form--below.string")
      expect(page).not_to have_css(".attribute-form--beside")
    end

    it "runs typed fields across the whole row" do
      render_inline(editor(setting("offers.feature_name", "Angebote"), :value, :string))

      column = page.find(".attribute-form--below").ancestor("[class*='kern-col']", order: :reverse,
match: :first)

      expect(column[:class].split).to eq ["kern-col-12"]
    end
  end

  describe "switch" do
    it "names its state next to the switch" do
      render_inline(editor(setting("process.offers", "active"), :value, :boolean))

      expect(page).to have_css(".attribute-form__state[aria-hidden='true']", text: "Aktiviert")
    end

    it "says when it is off" do
      render_inline(editor(setting("process.offers", nil), :value, :boolean))

      expect(page).to have_css(".attribute-form__state", text: "Deaktiviert")
    end
  end

  describe "select" do
    it "saves on change without a save button" do
      render_inline(editor(setting("offers.reminder_interval", "off"), :value, :select,
                                        select_options: %w[off quarterly]))

      select = page.find("select")

      expect(select["data-action"]).to eq "change->components-adm-attribute-editor#submit"
      expect(select["aria-labelledby"]).to be_present
      expect(page).not_to have_button(type: "submit")
    end
  end

  describe "colour" do
    it "shows the hex value next to the swatch and saves without a button" do
      render_inline(editor(setting("map.polygon_color", "#003399"), :value, :color))

      expect(page).to have_css(".attribute-form__color-value", text: "#003399")
      expect(page).to have_css("form[data-adm-color-picker-auto-submit-value='true']")
      expect(page).not_to have_button(type: "submit")
    end
  end

  describe "text fields" do
    let(:intro) { setting("adm.offers.intro_text", "Kurz") }

    it "shows the limit under a text area without a placeholder" do
      render_inline(editor(intro, :value, :text))

      textarea = page.find("textarea")
      hint = page.find(".attribute-form__hint")

      expect(textarea["placeholder"]).to be_nil
      expect(textarea["maxlength"]).to eq "350"
      expect(hint.text).to eq "Höchstens 350 Zeichen"
      expect(textarea["aria-describedby"].split).to include(hint[:id])
      expect(page).to have_css("button[type=submit]", text: "Speichern")
    end

    it "has no limit and no hint where none is set" do
      render_inline(editor(setting("offers.feature_name", "Angebote"), :value, :string))

      input = page.find("input[type='text']")

      expect(input["placeholder"]).to be_nil
      expect(input["maxlength"]).to be_nil
      expect(page).not_to have_css(".attribute-form__hint")
      expect(page).to have_css("button[type=submit]", text: "Speichern")
    end

    it "takes a limit from the options" do
      render_inline(editor(setting("offers.feature_name", "Angebote"), :value, :string,
                                        max_length: 40))

      expect(page.find("input[type='text']")["maxlength"]).to eq "40"
      expect(page).to have_css(".attribute-form__hint", text: "Höchstens 40 Zeichen")
    end
  end

  describe "success message" do
    it "is announced and stays five seconds" do
      vc_test_controller.flash.now[:success] = "Gespeichert"

      render_inline(editor(setting("process.offers", "active"), :value, :boolean))

      message = page.find(".input-success-message")

      expect(message[:role]).to eq "status"
      expect(message["data-auto-remove-delay-value"]).to eq "5000"
      expect(message).to have_text("Gespeichert")
    end
  end
end
