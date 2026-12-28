class Shared::ProjektLabelsComponent < ApplicationComponent
  delegate :toggle_element_in_array, to: :helpers

  # How many topics a card names before it counts the rest.
  COMPACT_LIMIT = 2

  # limit: how many topics the quiet row names; nil names them all (the detail page)
  def initialize(projekt_phase_id: nil, resource: nil, compact: false, limit: COMPACT_LIMIT)
    @compact = compact
    @limit = limit

    if projekt_phase_id
      @projekt_phase = ProjektPhase.find(projekt_phase_id)
      @projekt_labels = @projekt_phase.projekt_labels
    elsif resource
      @projekt_phase = resource.projekt_phase
      @projekt_labels = resource.projekt_labels
    end
  end

  # A card names its topics in the text, quietly: the first ones by name, the
  # rest as a number that keeps their names for whoever asks.
  def compact?
    @compact
  end

  def render?
    !compact? || @projekt_labels.present?
  end

  def named_labels
    @limit ? @projekt_labels.to_a.first(@limit) : @projekt_labels.to_a
  end

  def more_labels
    @limit ? @projekt_labels.to_a.drop(@limit) : []
  end

  def more_names
    more_labels.map(&:name).join(", ")
  end

  def labels_name
    @projekt_phase&.labels_name.presence || t("custom.user_resources.sheet.labels_default_name")
  end

  def filter_link?
    controller_name == "pages"
  end

  def label_selected?(label)
    params[:projekt_label_ids].present? && params[:projekt_label_ids].include?(label.id.to_s)
  end

  def link_path(label)
    selected_projekt_labels = params[:projekt_label_ids].dup
    url_to_footer_tab(remote: true, projekt_label_ids: toggle_element_in_array(selected_projekt_labels, label.id.to_s))
  end

  def footer_tab_back_button_url(label)
    selected_projekt_labels = params[:projekt_label_ids].dup

    if controller_name == "pages" &&
        !helpers.request.path.starts_with?("/projekts")

      url_to_footer_tab(projekt_label_ids: toggle_element_in_array(selected_projekt_labels, label.id.to_s))
    else
      "empty"
    end
  end
end
