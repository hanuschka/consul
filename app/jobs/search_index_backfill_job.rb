class SearchIndexBackfillJob < ApplicationJob
  queue_as :default

  def self.backfill(model, preloads = [])
    model.unscoped.where(search_text: nil).preload(preloads).find_each do |record|
      record.calculate_tsvector
    rescue StandardError => e
      Rails.logger.error("[SearchIndexBackfillJob] #{model.name} #{record.id}: #{e.message}")

      if defined?(Sentry)
        Sentry.capture_exception(e, extra: { model: model.name, id: record.id })
      end
    end
  end

  def self.preloads_by_model
    {
      Projekt => [{ page: :translations }],
      DeficiencyReport => %i[translations author],
      Offer => %i[translations provider],
      Proposal => %i[translations author geozone],
      Budget::Investment => %i[translations author heading],
      Idea => %i[translations author],
      Poll => %i[translations],
      Poll::Question => %i[translations author proposal],
      Legislation::Proposal => %i[author geozone],
      MunicipalPlan => %i[translations],
      AdminAsset => [],
      AdminImage => []
    }
  end

  def perform
    self.class.preloads_by_model.each do |model, preloads|
      self.class.backfill(model, preloads)
    end

    schedule_visibility_boundaries
  end

  private

    def schedule_visibility_boundaries
      SiteCustomization::ContentBlock
        .where.not(projekt_id: nil)
        .where(visible: true)
        .where("visible_from > :since OR visible_until > :since", since: 1.minute.ago)
        .find_each { |content_block| Projekts::ReindexSearchJob.schedule_for(content_block) }
    end
end
