# One projekt in the "Projekte" tab of the newsletter template selector. The
# tile carries only what tells projekts apart; the email block itself is
# fetched when the tile is picked, so the selector stays small however many
# projekts an instance has.
class Newsletters::ProjektTemplateItemComponent < ApplicationComponent
  with_collection_parameter :projekt

  attr_reader :projekt

  def initialize(projekt:)
    @projekt = projekt
  end

  private

    def title
      projekt.title
    end

    def runtime
      @runtime ||= Newsletters::ProjektRuntimeTextService.call(projekt)
    end

    def thumbnail?
      projekt.image.present? && projekt.image.attachment.attached?
    end

    def thumbnail_path
      polymorphic_path(projekt.image.variant(:thumb2))
    end

    def block_url
      adm_newsletter_projekt_block_path(projekt)
    end
end
