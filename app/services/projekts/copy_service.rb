# A copy within this instance. The source is serialized first, exactly as it
# would be for another instance -- the bundle simply keeps its binaries and its
# references to rows only this instance has.
class Projekts::CopyService < ApplicationService
  def initialize(source:, copy:)
    @source = source
    @copy = copy
    @id_map = Projekts::Copying::IdMap.new
  end

  def call
    result = Projekts::Copying::CopyRunner.call(
      bundle: Projekts::SerializeForCopy.call(source: source),
      copy: copy,
      record_copier: record_copier,
      id_map: id_map,
      source_hosts: own_hosts
    )
    return result if !result.success?

    # The map travels out with the result so a caller can tell which source
    # record each copied one came from (the job pairs Mitmachbox phases with it).
    ServiceResult.success(
      projekt: result.projekt,
      skipped_blobs: result.skipped_blobs,
      id_map: id_map
    )
  end

  private

    attr_reader :source, :copy, :id_map

    def own_hosts
      [Setting["url"].to_s[%r{\Ahttps?://([^/?#]+)}i, 1], UrlOptions.default&.dig(:host)]
    end

    def record_copier
      Projekts::Copying::RecordCopier.new(
        id_map: id_map,
        reader: Projekts::Copying::AttributeReader.new(author: copy.author),
        blob_copier: Projekts::Copying::BlobCopier.new(id_map: id_map),
        enforce_validations: false
      )
    end
end
