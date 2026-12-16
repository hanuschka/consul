# Content of the template selector, loaded into the dialog over AJAX: a rail
# of categories on the left and one panel of tiles per category, followed by
# the saved blocks. The rail keeps the markup contract of App.Tabs (.js-tabs
# root, .js-tab links with the panel as href, .shared-tabs-panel panels).
class Projekts::ContentBlockTemplatesSelectorContentComponent < ApplicationComponent
  Tab = Struct.new(:id, :name, :count, :active, keyword_init: true) do
    def active?
      active == true
    end
  end

  EMAIL_DEFAULTS_ID = "emailDefaults".freeze
  NEWSLETTER_PROJEKTS_ID = "newsletterProjekts".freeze
  GLOBAL_BLOCKS_ID = "globalContentBlocks".freeze
  USER_BLOCKS_ID = "userContentBlocks".freeze

  def initialize(templates_by_category: [], context: "projekt")
    @templates_by_category = templates_by_category
    @context = context
  end

  def templates_by_category
    @templates_by_category
  end

  def category_id(category)
    category["name"].to_s.parameterize
  end

  def newsletter_context?
    @context == "newsletter"
  end

  def newsletter_email_template_names
    Newsletters::ContentBlockTemplatesSelectorComponent::EMAIL_TEMPLATE_NAMES
  end

  def newsletter_email_template_dir
    Newsletters::ContentBlockTemplatesSelectorComponent::TEMPLATE_DIR
  end

  # Projekts a newsletter may advertise: the ones any visitor can open, so
  # no group-restricted or deactivated projekt ends up in an email.
  def newsletter_projekts
    @newsletter_projekts ||=
      Projekt
        .visible_for(nil)
        .includes(page: [:translations, { image: { attachment_attachment: :blob } }])
        .order(created_at: :desc)
        .to_a
  end

  def global_content_blocks
    @global_content_blocks ||= SavedContentBlock.global.for_context(@context).order(:created_at).to_a
  end

  def user_content_blocks
    @user_content_blocks ||=
      SavedContentBlock.for_user(helpers.current_user).for_context(@context).order(:created_at).to_a
  end

  private

    def template_tabs
      @template_tabs ||= build_template_tabs
    end

    def build_template_tabs
      tabs = []

      if newsletter_context?
        tabs << Tab.new(id: EMAIL_DEFAULTS_ID, name: newsletter_text("tabs.email_defaults"),
                        count: newsletter_email_template_names.size)
      end

      templates_by_category.each do |category_data|
        category = category_data["category"]
        tabs << Tab.new(id: category_id(category), name: category_name(category),
                        count: (category_data["templates"] || []).size)
      end

      if newsletter_context?
        tabs << Tab.new(
          id: NEWSLETTER_PROJEKTS_ID,
          name: newsletter_text("tabs.projekts"),
          count: newsletter_projekts.size
        )
      end

      tabs.first&.active = true
      tabs
    end

    def saved_tabs
      [
        Tab.new(id: GLOBAL_BLOCKS_ID, name: saved_text("tabs.internal_content_blocks"),
                count: global_content_blocks.size),
        Tab.new(id: USER_BLOCKS_ID, name: saved_text("tabs.own_content_blocks"),
                count: user_content_blocks.size)
      ].tap { |tabs| tabs.first.active = true if template_tabs.empty? }
    end

    def tabs
      @tabs ||= template_tabs + saved_tabs
    end

    def active_tab_id
      tabs.find(&:active?)&.id
    end

    def panel_id(tab_id)
      "contentBlockSelectorTab--#{tab_id}"
    end

    def tab_link_id(tab_id)
      "contentBlockSelectorTabLink--#{tab_id}"
    end

    def panel_classes(tab_id)
      ["shared-tabs-panel", "custom-content-block-templates-selector--panel",
       ("is-active" if tab_id == active_tab_id)].compact.join(" ")
    end

    def panel_attributes(tab_id)
      {
        id: panel_id(tab_id),
        class: panel_classes(tab_id),
        role: "tabpanel",
        aria: { labelledby: tab_link_id(tab_id) },
        tabindex: "-1"
      }
    end

    # The catalogue delivers category names in German only; the selector
    # names them per category id and falls back to the catalogue name.
    def category_name(category)
      fallback = category["name_de"].presence || category["name"].to_s
      return fallback if category["id"].blank?

      selector_text("categories.#{category["id"]}", default: fallback)
    end

    def selector_text(key, **options)
      t("custom.projekt.content_block_templates_selector.#{key}", **options)
    end

    def saved_text(key)
      selector_text(key.start_with?("tabs.") ? key : "saved_content_blocks.#{key}")
    end

    def newsletter_text(key)
      t("custom.newsletters.content_block_templates_selector.#{key}")
    end

    def saved_sections
      [
        { id: GLOBAL_BLOCKS_ID, type: "global", blocks: global_content_blocks },
        { id: USER_BLOCKS_ID, type: "user", blocks: user_content_blocks }
      ]
    end
end
