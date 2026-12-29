module MachineTranslatable
  extend ActiveSupport::Concern

  included do
    translation_class.after_commit(on: :create) do
      MachineTranslation::Enqueuer.new(self, created: true).call
    end

    translation_class.after_commit(on: :update) do
      MachineTranslation::Enqueuer.new(self).call
    end
  end

  # Takes over every language of another record, the authored one first: the oldest
  # translation is what counts as authored, on the copy as well.
  def copy_translations_from(source)
    globalize.reset

    source.translations.sort_by { |row| [row.created_at, row.id] }.each do |row|
      self.class.translated_attribute_names.each do |name|
        globalize.write(row.locale, name, row.read_attribute(name))
      end
    end
  end
end
