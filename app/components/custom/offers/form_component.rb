class Offers::FormComponent < ApplicationComponent
  include TranslatableFormHelper
  include GlobalizeHelper

  # The sections of the form, in their order on the page, each with its symbol.
  SECTIONS = {
    offer: "fa-bullhorn",
    image: "fa-image",
    categories: "fa-th-large",
    location: "fa-map-marker-alt",
    details: "fa-info-circle",
    contact: "fa-address-card"
  }.freeze

  REQUIRED_SECTIONS = %i[offer categories].freeze

  # Recommended lengths; the counters below the fields show them, nothing is cut.
  TITLE_LENGTH = 80
  DESCRIPTION_LENGTH = 500

  CONTACT_FIELDS = %i[contact_name contact_phone contact_email contact_website].freeze

  attr_reader :offer, :category_groups, :providers
  delegate :back_link_to, :ck_editor_class, :offers_images?, to: :helpers

  def initialize(offer, category_groups:, providers:)
    @offer = offer
    @category_groups = category_groups
    @providers = providers
  end

  def title
    if offer.new_record?
      t("custom.offers.new.title")
    else
      t("custom.offers.edit.title")
    end
  end

  def submit_text
    if offer.new_record?
      t("custom.offers.form.submit.new")
    else
      t("custom.offers.form.submit.edit")
    end
  end

  def submit_note
    if offer.new_record?
      t("custom.offers.form.submit.note.new")
    else
      t("custom.offers.form.submit.note.edit")
    end
  end

  def sections
    SECTIONS.keys.select { |section| section != :image || offers_images? }
  end

  def section_icon(section)
    SECTIONS.fetch(section)
  end

  def section_id(section)
    "offer-form-#{section}"
  end

  def section_title(section)
    t("custom.offers.form.sections.#{section}")
  end

  def section_number(section)
    sections.index(section) + 1
  end

  def required_section?(section)
    REQUIRED_SECTIONS.include?(section)
  end

  # Every section starts with its number, the title and one line on what it is
  # for, and a note on the right when nothing in it is required.
  def section_heading(section)
    tag.div(class: "offer-form--section-head") do
      safe_join([
        tag.span(section_number(section), class: "offer-form--section-number", "aria-hidden": "true"),
        tag.div do
          safe_join([
            tag.h2(section_title(section), class: "offer-form--section-title", id: "#{section_id(section)}-title"),
            tag.p(t("custom.offers.form.sublines.#{section}"), class: "offer-form--section-subline")
          ])
        end,
        (tag.span(t("custom.offers.form.optional"), class: "offer-form--optional") unless required_section?(section))
      ].compact)
    end
  end

  # The required entries one by one, for the list beside the form: a key the
  # script finds the field by, the name and the place to jump to.
  def required_items
    items = [
      [:title, Offer.human_attribute_name(:title), "offer-form-field-title"],
      [:short_description, Offer.human_attribute_name(:short_description), "offer-form-field-short_description"]
    ]
    items << [:provider, Offer.human_attribute_name(:provider), "offer-form-field-provider"] if provider_required?
    required_category_groups.each do |group|
      items << [group.param_key.to_sym, group.name, kind_id(group.param_key)]
    end
    items
  end

  def required_item_done?(key)
    case key
    when :title then offer.title.present?
    when :short_description then !short_description_blank?
    when :provider then offer.provider_id.present?
    else
      group = required_category_groups.find { |required_group| required_group.param_key == key.to_s }
      group.present? && offer.categories_of(group).any?
    end
  end

  def required_open_count
    required_items.count { |key, _, _| !required_item_done?(key) }
  end

  def required_share
    total = required_items.size
    ((total - required_open_count) * 100.0 / total).round
  end

  def required_head
    count = required_open_count
    count.zero? ? t("custom.offers.form.progress.head.complete") : t("custom.offers.form.progress.head.missing", count: count)
  end

  def kind_id(kind)
    "offer-form-kind-#{kind}"
  end

  def count_text(text, max)
    "#{plain_length(text)} / #{max}"
  end

  def over_length?(text, max)
    plain_length(text) > max
  end

  # How many required entries of a section are still empty, as the page is
  # rendered. The script of the form keeps the count up to date while typing.
  def missing_count(section)
    case section
    when :offer
      [offer.title.blank?, short_description_blank?, provider_required? && offer.provider_id.blank?].count(true)
    when :categories
      required_category_groups.count { |group| offer.categories_of(group).none? }
    else
      0
    end
  end

  # Whether an optional section holds anything yet, as the page is rendered.
  def filled?(section)
    case section
    when :image
      offer.image.present? && (offer.image.attachment.attached? || offer.image.credits.present?)
    when :location
      offer.address.present? || map_features?
    when :details
      [offer.times, offer.costs, offer.registration, offer.expires_on].any?(&:present?)
    when :contact
      [offer.contact_name, offer.contact_phone, offer.contact_email, offer.contact_website].any?(&:present?)
    else
      false
    end
  end

  # A required section is complete when nothing required is missing, an
  # optional one as soon as something is filled in.
  def done?(section)
    required_section?(section) ? missing_count(section).zero? : filled?(section)
  end

  def state_icon(section)
    if done?(section)
      "fas fa-check-circle"
    elsif required_section?(section)
      "far fa-circle"
    else
      ""
    end
  end

  def progress_note(section)
    unless required_section?(section)
      return filled?(section) ? t("custom.offers.form.progress.filled") : t("custom.offers.form.progress.optional")
    end

    count = missing_count(section)

    if count.zero?
      t("custom.offers.form.progress.complete")
    else
      t("custom.offers.form.progress.missing", count: count)
    end
  end

  def progress_texts
    {
      one: t("custom.offers.form.progress.missing.one"),
      other: t("custom.offers.form.progress.missing.other"),
      complete: t("custom.offers.form.progress.complete"),
      filled: t("custom.offers.form.progress.filled"),
      optional: t("custom.offers.form.progress.optional"),
      head_one: t("custom.offers.form.progress.head.missing.one"),
      head_other: t("custom.offers.form.progress.head.missing.other"),
      head_complete: t("custom.offers.form.progress.head.complete"),
      item_done: t("custom.offers.form.progress.item.done"),
      item_open: t("custom.offers.form.progress.item.open")
    }
  end

  # Texts the script writes into the preview card while the form is filled in.
  def preview_texts
    {
      title: t("custom.offers.form.preview.title_placeholder"),
      description: t("custom.offers.form.preview.description_placeholder"),
      location_types: Offer::LOCATION_TYPES.index_with { |type| t("custom.offers.location_types.#{type}") }
    }
  end

  def preview_date
    l((offer.updated_at || Time.current).to_date, format: "%d.%m.%Y")
  end

  def preview_provider_name
    (fixed_provider || offer.provider)&.name
  end

  def preview_provider_logo_url
    helpers.offer_provider_logo_url(fixed_provider || offer.provider)
  end

  def preview_category_names(kind)
    offer.categories_of(kind).map(&:name).select(&:present?)
  end

  def preview_image
    offer.image if offer.image&.persisted? && offer.image.attachment.attached?
  end

  # Week days from Monday, as the short name on the button and the full name
  # for screen readers.
  def week_days
    short = I18n.t("date.abbr_day_names").rotate
    long = I18n.t("date.day_names").rotate
    short.zip(long)
  end

  # How the script writes days and times into the field "Zeiten".
  def times_texts
    {
      by_arrangement: t("custom.offers.form.times.by_arrangement"),
      range: t("custom.offers.form.times.range"),
      from: t("custom.offers.form.times.from"),
      separator: t("custom.offers.form.times.separator")
    }
  end

  # The cost switch: no answer, free of charge, or a fee described in the text.
  def costs_choice
    costs = offer.costs.to_s.strip
    if costs.blank?
      "none"
    elsif costs.casecmp?(t("custom.offers.form.costs.free_text"))
      "free"
    else
      "paid"
    end
  end

  def registration_required?
    offer.registration.present?
  end

  # The contact of the last offer per provider, to take over with one click.
  # Providers only keep a name, so this is the only stored contact there is.
  def contact_suggestions
    @contact_suggestions ||= begin
      provider_ids = providers.map(&:id)
      return {} if provider_ids.empty?

      Offer.where(provider_id: provider_ids)
           .where.not(id: offer.id)
           .where(CONTACT_FIELDS.map { |field| "COALESCE(offers.#{field}, '') <> ''" }.join(" OR "))
           .select("DISTINCT ON (offers.provider_id) offers.*")
           .order(:provider_id, updated_at: :desc)
           .includes(:translations)
           .to_h do |last_offer|
             [last_offer.provider_id.to_s,
              CONTACT_FIELDS.index_with { |field| last_offer.public_send(field).to_s }.merge(title: last_offer.title.to_s)]
           end
    end
  end

  def current_provider_id
    (fixed_provider || offer.provider)&.id
  end

  def provider_initials(name)
    name.to_s.split(/[\s-]+/).reject(&:blank?).first(2).map { |word| word[0] }.join.upcase
  end

  def required_category_groups
    category_groups.select(&:required?)
  end

  def category_hint(group)
    t("custom.offers.form.hints.category_kinds.#{group.key}") if group.predefined?
  end

  def show_provider_select?
    administrator? || (offer.new_record? && providers.many?)
  end

  def provider_required?
    show_provider_select? && !administrator?
  end

  # Administrators assign the provider beside the form: it is administration,
  # not part of the offer.
  def provider_beside_form?
    administrator?
  end

  # The provider an account submits for when there is nothing to choose: its
  # only provider, or the provider of the offer it edits.
  def fixed_provider
    return if administrator? || show_provider_select?

    offer.provider || (providers.first if providers.one?)
  end

  # Every choice carries the address of its logo, so the preview card can follow the selection.
  def provider_choices
    providers.map do |provider|
      [provider.name, provider.id, { "data-logo": helpers.offer_provider_logo_url(provider) }.compact]
    end
  end

  def provider_select_options
    options = { hint: t("custom.offers.form.hints.provider") }

    if administrator?
      options.merge(label: Offer.human_attribute_name(:provider),
                    include_blank: t("custom.offers.form.provider_blank"))
    else
      options.merge(label: required_label(Offer.human_attribute_name(:provider)),
                    prompt: t("custom.offers.form.provider_prompt"))
    end
  end

  # The label names the field and carries a visible "Pflichtfeld" tag, which
  # screen readers read out as part of the label.
  def required_label(text)
    safe_join([text, " ", required_tag])
  end

  def required_tag
    tag.span(t("custom.offers.form.required"), class: "offer-form--required")
  end

  private

    def administrator?
      current_user.administrator?
    end

    def map_features?
      features = offer.map_location&.features
      features = JSON.parse(features) if features.is_a?(String)
      features.is_a?(Hash) && features["features"].present?
    rescue JSON::ParserError
      false
    end

    def plain_text(text)
      Nokogiri::HTML5.fragment(text.to_s).text.tr("\u00a0", " ").strip
    end

    def plain_length(text)
      plain_text(text).length
    end

    def short_description_blank?
      Nokogiri::HTML5.fragment(offer.short_description.to_s).text.tr(" ", " ").strip.blank?
    end
end
