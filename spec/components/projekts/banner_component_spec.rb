require "rails_helper"

describe Projekts::BannerComponent, type: :component do
  let(:projekt) do
    create(:projekt, total_duration_start: Date.new(2026, 11, 1),
                     total_duration_end: 2.months.from_now.to_date)
  end
  let(:custom_page) { projekt.page }
  let(:user) { nil }

  before do
    allow(vc_test_controller).to receive(:current_user).and_return(user)
    custom_page.update!(title: "Stadtpark", status: "published")
  end

  def phases_in_sidebar(value)
    setting = ProjektSetting.find_or_create_by!(
      projekt: projekt, key: "projekt_feature.sidebar.show_phases_in_projekt_page_sidebar"
    )
    setting.update!(value: value)
  end

  def running_phases(count)
    count.times.map do |index|
      create(:proposal_phase, projekt: projekt, active: true, given_order: index + 1,
                              start_date: 2.days.ago, end_date: 9.days.from_now)
    end
  end

  def banner_text(key, **options)
    I18n.t("custom.projekts.page.sidebar.banner.#{key}", **options)
  end

  def upload_text(key, **options)
    I18n.t("custom.projekts.banner_upload.#{key}", **options)
  end

  def long_date(date)
    I18n.l(date, format: :long)
  end

  def render_for_manager
    with_request_url("/#{custom_page.slug}") do
      render_inline(Projekts::BannerComponent.new(custom_page: custom_page))
    end
  end

  describe "the chip of the dates" do
    it "puts start and end of the projekt in one chip" do
      render_inline(Projekts::BannerComponent.new(custom_page: custom_page))

      range = banner_text("date_range_chip", start: long_date(projekt.total_duration_start),
                                             end: long_date(projekt.total_duration_end))
      expect(range).to include(long_date(projekt.total_duration_start), long_date(projekt.total_duration_end))
      expect(page).to have_css(".custom-page--banner-chip.-date", count: 1, text: range)
    end

    it "names the one date that is shown" do
      projekt.update!(show_end_date_in_frontend: false)
      render_inline(Projekts::BannerComponent.new(custom_page: custom_page))

      start_only = banner_text("start_date_chip", date: long_date(projekt.total_duration_start))
      expect(page).to have_css(".custom-page--banner-chip.-date", count: 1, text: start_only)
      expect(page).to have_no_css(".custom-page--banner-chip", text: long_date(projekt.total_duration_end))

      projekt.update!(show_start_date_in_frontend: false, show_end_date_in_frontend: true)
      render_inline(Projekts::BannerComponent.new(custom_page: custom_page))

      end_only = banner_text("end_date_chip", date: long_date(projekt.total_duration_end))
      expect(page).to have_css(".custom-page--banner-chip.-date", count: 1, text: end_only)
      expect(page).to have_no_css(".custom-page--banner-chip", text: long_date(projekt.total_duration_start))
    end

    it "has no chip without a date to show" do
      projekt.update!(show_start_date_in_frontend: false, show_end_date_in_frontend: false)
      render_inline(Projekts::BannerComponent.new(custom_page: custom_page))

      expect(page).to have_no_css(".custom-page--banner-chip.-date")
    end
  end

  describe "the chips of the running phases" do
    before { phases_in_sidebar("active") }

    it "shows up to three phases, each as a link to its tab" do
      running_phases(3)
      render_inline(Projekts::BannerComponent.new(custom_page: custom_page))

      expect(page).to have_css("a.custom-page--banner-chip.-running.js-banner-phase-chip", count: 3)
      expect(page).to have_css("a.custom-page--banner-chip.js-sidebar-phase-link", count: 3)
      expect(page).to have_no_css(".custom-page--banner-chip.-more")
    end

    it "gathers the phases beyond the third in one chip that leads to the bar of the phases" do
      running_phases(5)
      render_inline(Projekts::BannerComponent.new(custom_page: custom_page))

      expect(page).to have_css("a.custom-page--banner-chip.-running", count: 3)
      more = "a.custom-page--banner-chip.-more.js-banner-phase-chip"
      expect(page).to have_css("#{more}[href='#projekt-footer']",
                               count: 1, text: banner_text("more_phases_chip", count: 2))
      expect(page).to have_css(".custom-page--banner-chip.-more .show-for-sr",
                               exact_text: banner_text("more_phases_hidden", count: 2))
    end

    it "speaks of one further phase in the singular" do
      running_phases(4)
      render_inline(Projekts::BannerComponent.new(custom_page: custom_page))

      one_more = banner_text("more_phases_hidden", count: 1)
      expect(page).to have_css(".custom-page--banner-chip.-more",
                               text: banner_text("more_phases_chip", count: 1))
      expect(page).to have_css(".custom-page--banner-chip.-more .show-for-sr", exact_text: one_more)
      expect(one_more).not_to eq banner_text("more_phases_hidden", count: 2)
    end

    it "shows no phases to visitors where the phases are switched off in the sidebar" do
      phases_in_sidebar("")
      running_phases(5)
      render_inline(Projekts::BannerComponent.new(custom_page: custom_page))

      expect(page).to have_no_css(".js-banner-phase-chip")
    end
  end

  describe "the line of the projekt above" do
    let(:parent) { create(:projekt) }

    before do
      parent.page.update!(title: "Gartenstadt", status: "published")
      projekt.update!(parent: parent)
    end

    it "leads back to the projekt above, before the title" do
      render_inline(Projekts::BannerComponent.new(custom_page: custom_page))

      text_block = ".custom-page--banner-text-section-wrapper"
      expect(page).to have_css("#{text_block} > a.custom-page--banner-parent:first-child",
                               text: "Gartenstadt")
      expect(page).to have_css("a.custom-page--banner-parent[href='#{parent.page.url}']")
      expect(page).to have_css(".custom-page--banner-parent .show-for-sr", text: banner_text("parent_prefix"))
    end

    it "is left out where the visitor may not see the projekt above" do
      allow_any_instance_of(Projekt).to receive(:visible_for?).and_return(false)
      render_inline(Projekts::BannerComponent.new(custom_page: custom_page))

      expect(page).to have_no_css(".custom-page--banner-parent")
    end
  end

  it "has no line of a projekt above on a projekt of the first level" do
    render_inline(Projekts::BannerComponent.new(custom_page: custom_page))

    expect(page).to have_no_css(".custom-page--banner-parent")
    expect(page).to have_css("h1.custom-page--banner-title", text: "Stadtpark")
  end

  describe "the look of the head" do
    def render_with(style)
      set_setting("extended_option.general.projekt_head_style", style)
      render_inline(Projekts::BannerComponent.new(custom_page: custom_page))
    end

    it "keeps the pattern and the soft edge by default and for an unknown value" do
      expect(Setting.defaults[:"extended_option.general.projekt_head_style"]).to eq "pattern_soft"

      ["pattern_soft", "striped", "", nil].each do |style|
        render_with(style)

        expect(page).to have_css(".custom-page--banner-wrapper")
        expect(page).to have_no_css(".custom-page--banner-wrapper.-plain")
        expect(page).to have_no_css(".custom-page--banner-wrapper.-clear-edge")
      end
    end

    it "takes surface and edge of the picture from the setting" do
      render_with("plain_clear")
      expect(page).to have_css(".custom-page--banner-wrapper.-plain.-clear-edge")

      render_with("plain_soft")
      expect(page).to have_css(".custom-page--banner-wrapper.-plain:not(.-clear-edge)")

      render_with("pattern_clear")
      expect(page).to have_css(".custom-page--banner-wrapper.-clear-edge:not(.-plain)")
    end
  end

  describe "the picture" do
    it "is left out for visitors while there is none" do
      render_inline(Projekts::BannerComponent.new(custom_page: custom_page))

      expect(page).to have_no_css(".custom-page--banner-image")
      expect(page).to have_no_css(".custom-page--banner-empty")
    end

    context "with a picture" do
      before do
        image = custom_page.build_image(user: create(:user))
        image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
        image.save!(validate: false)
      end

      it "comes in the size of the head and in the double size for dense screens" do
        render_inline(Projekts::BannerComponent.new(custom_page: custom_page.reload))

        link = ".custom-page--banner-image a.glightbox"
        expect(page).to have_css("#{link} img.resource-image--main[srcset*=' 2x']")
        expect(page).to have_no_css(".custom-page--banner-empty")
      end
    end

    context "for the manager of the projekt" do
      let(:user) { create(:administrator).user }

      it "shows a place with the two ways to a picture and keeps the mark the preview looks for" do
        render_for_manager

        expect(page).to have_css(".projekt-image-upload-wrapper .custom-page--banner-empty")
        expect(page).to have_css(".custom-page--banner-empty-title", text: upload_text("empty_title"))
        expect(page).to have_css("button.js-projekt-banner--image-upload-trigger",
                                 text: upload_text("empty_upload"))
        expect(page).to have_css(".custom-page--banner-empty button.js-projekt-banner--image-generate-button",
                                 text: upload_text("empty_generate"))
        expect(page).to have_css(".custom-page--banner-empty-hint", text: "1200 × 720 px")
        expect(page).to have_css(".custom-page--banner-image .resource-image--missing-image-placeholder")
        expect(page).to have_css("input#projektImageUploadInput", visible: :all)
      end

      it "greys the chips of the phases where the phases are switched off in the sidebar" do
        phases_in_sidebar("")
        running_phases(5)
        render_for_manager

        expect(page).to have_css(".js-banner-phase-chip.-deactivated", count: 4)
      end
    end
  end
end
