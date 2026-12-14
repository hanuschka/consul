load Rails.root.join("app", "helpers", "application_helper.rb")

module ApplicationHelper
  def url_to_footer_tab(
    remote: false,
    pagination_page: nil,
    filter: nil,
    order: nil,
    category_ids: nil,
    projekt_label_ids: nil,
    sentiment_id: nil,
    section: nil,
    extras: {}
  )
    return "" unless params[:projekt_phase_id].present?

    projekt_phase = ProjektPhase.find(params[:projekt_phase_id])
    permitted = params.permit(
      :page, :filter, :order, :sentiment_id, :section,
      :annotation_id, :proposal_view_mode, :my_posts_filter, :search,
      projekt_label_ids: [], category_ids: []
    )
    url_options = {
      page: pagination_page || permitted[:page],
      filter: filter || permitted[:filter],
      order: order || permitted[:order],
      projekt_label_ids: projekt_label_ids || permitted[:projekt_label_ids],
      sentiment_id: sentiment_id || permitted[:sentiment_id],
      category_ids: category_ids || permitted[:category_ids],
      section: section || permitted[:section],
      annotation_id: permitted[:annotation_id],
      proposal_view_mode: permitted[:proposal_view_mode],
      my_posts_filter: permitted[:my_posts_filter],
      # The search term stays while a filter, a sorting or a page is chosen.
      search: permitted[:search].presence
    }

    url_options.reject! { |k, v| k == :sentiment_id && v == 0 }

    if remote
      projekt_phase_footer_tab_page_path(projekt_phase.projekt.page, projekt_phase.id, **url_options, **extras)
    else
      page_path(projekt_phase.projekt.page.slug, projekt_phase_id: projekt_phase.id, **url_options, **extras)
    end
  end

  def projekt_footer_phase_filter_url(projekt_phase)
    projekt_phase_footer_tab_page_path(projekt_phase.projekt.page, projekt_phase.id)
  end

  def page_entries_info(collection, entry_name: nil)
    records = collection.respond_to?(:records) ? collection.records : collection.to_a
    page_size = records.size
    entry_name = if entry_name
                   entry_name.pluralize(page_size, I18n.locale)
                 else
                   collection.entry_name(count: page_size)
                 end

    if collection.total_pages < 2
      t('helpers.page_entries_info.one_page.display_entries', entry_name: entry_name, count: collection.total_count)
    else
      from = collection.offset_value + 1
      to =
        if collection.is_a? ::Kaminari::PaginatableArray
          [collection.offset_value + collection.limit_value, collection.total_count].min
        else
          collection.offset_value + page_size
        end

      t('helpers.page_entries_info.more_pages.display_entries', entry_name: entry_name, total: collection.total_count)
    end.html_safe
  end
end
