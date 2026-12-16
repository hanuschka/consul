class Projekts::ReindexSearchJob < ApplicationJob
  queue_as :default

  def self.schedule_for(content_block)
    return if content_block.projekt_id.blank?

    content_block.visibility_boundaries.each do |boundary|
      set(wait_until: boundary).perform_later(content_block.projekt_id)
    end
  end

  def perform(projekt_id)
    Projekt.reindex_search(projekt_id)
  end
end
