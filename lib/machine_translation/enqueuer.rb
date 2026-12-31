class MachineTranslation::Enqueuer
  # Nothing is translated while a contribution is a draft: its text is still being written, and
  # nobody but the author can read it. Handing it in catches up on that.
  def self.call_for_published(resource)
    authored = MachineTranslation.all_translations(resource).order(:created_at, :id).first

    new(authored, created: true, published: true).call if authored
  end

  def initialize(translation, created: false, published: false)
    @translation = translation
    @created = created
    @published = published
  end

  def call
    return unless MachineTranslation.enabled?
    return if MachineTranslation.suppressed?
    return if resource.nil?
    return unless published || content_changed?
    return if hidden_resource? || draft_resource?
    return if added_language?

    target_locales.each { |target_locale| enqueue(target_locale) }
  end

  private

    attr_reader :translation, :created, :published

    def resource
      @resource ||= translation.globalized_model
    end

    def source_locale
      translation.locale
    end

    def content_changed?
      translated_attribute_names.intersect?(translation.saved_changes.keys)
    end

    def translated_attribute_names
      MachineTranslation.attribute_names(resource.class).map(&:to_s)
    end

    def hidden_resource?
      resource.respond_to?(:hidden?) && resource.hidden?
    end

    def draft_resource?
      resource.has_attribute?(:draft) && resource.draft
    end

    # A language added to a text that was written in another one, by hand or because
    # the record was copied with all its languages, is no source for the others.
    def added_language?
      created && MachineTranslation.authored_locale(resource).to_s != source_locale.to_s
    end

    def target_locales
      locales = MachineTranslation.translatable_locales_from(source_locale)

      created ? locales - worded_locales : locales
    end

    def worded_locales
      MachineTranslation.all_translations(resource).select do |row|
        translated_attribute_names.any? { |name| row[name].present? }
      end.map { |row| row.locale.to_sym }
    end

    def enqueue(target_locale)
      return if pending?(target_locale)

      remote_translation = RemoteTranslation.new(remote_translatable: resource, locale: target_locale.to_s)
      remote_translation.source_locale = source_locale
      remote_translation.save
    end

    def pending?(target_locale)
      RemoteTranslation.where(remote_translatable: resource,
                              locale: target_locale.to_s,
                              error_message: nil).exists?
    end
end
