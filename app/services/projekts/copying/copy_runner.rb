# The one traversal of a projekt. A local copy and a cross-instance import both
# run it over a bundle of the same shape -- what tells them apart is only what
# their bundle contains, never the order or the rules below.
class Projekts::Copying::CopyRunner < ApplicationService
  def initialize(bundle:, copy:, record_copier:, id_map:, source_hosts: [])
    @bundle = bundle
    @copy = copy
    @record_copier = record_copier
    @id_map = id_map
    @source_hosts = source_hosts
  end

  # Each copied block would refresh the copy on its own, rereading every block
  # copied so far. The refreshes are only recorded while the copy runs, and the
  # copy is refreshed once at the end. A failed refresh is reported, but the
  # copy has committed by then and stays a success.
  def call
    Current.content_block_touched_projekt_ids = Set.new

    ActiveRecord::Base.transaction do
      copy_projekt
      copy_phases
      copy_content_blocks
      rewire_references
    end

    refresh_copy

    ServiceResult.success(projekt: copy, skipped_blobs: record_copier.blob_copier.skipped_blobs)
  rescue StandardError => e
    report_error(e, "failed")

    ServiceResult.failure(error: e.message, error_details: { class: e.class.name })
  ensure
    Current.content_block_touched_projekt_ids = nil
  end

  private

    attr_reader :bundle, :copy, :record_copier, :id_map, :source_hosts

    def copy_projekt
      Projekts::Copying::ProjektCopier.call(
        bundle: bundle, copy: copy,
        record_copier: record_copier
      )
    end

    def copy_phases
      Array(bundle["phases"]).each do |node|
        Projekts::Copying::PhaseCopier.call(
          node: node, copy_projekt: copy,
          record_copier: record_copier
        )
      end
    end

    def copy_content_blocks
      Projekts::Copying::ContentBlockCopier.call(
        bundle: bundle, copy: copy,
        record_copier: record_copier
      )
    end

    def refresh_copy
      if Current.content_block_touched_projekt_ids.include?(copy.id)
        copy.touch(:content_updated_at)
      end

      copy.reindex_search
    rescue StandardError => e
      report_error(e, "refresh failed")
    end

    def report_error(error, message)
      Rails.logger.error(
        "[Projekts::Copying::CopyRunner] #{message}: #{error.message}\n" \
        "#{Array(error.backtrace).first(10).join("\n")}"
      )

      if defined?(Sentry)
        Sentry.capture_exception(error, extra: { copy_projekt_id: copy.id })
      end
    end

    def rewire_references
      Projekts::Copying::ReferenceRewirer.call(
        bundle: bundle, copy: copy.reload, id_map: id_map, source_hosts: source_hosts
      )
    end
end
