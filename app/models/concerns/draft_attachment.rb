# A picture or document of a contribution that is still a draft. Until the contribution is handed in,
# only its author may see the file, so it is kept out of everything that lists files as such.
module DraftAttachment
  extend ActiveSupport::Concern

  DRAFTED_CLASSES = %w[Proposal Budget::Investment].freeze

  class_methods do
    # Files that belong to nothing stay in: they are what the overviews are there to find.
    def without_drafts
      DRAFTED_CLASSES.map(&:constantize).reduce(all) do |attachments, drafted_class|
        attachments.where(<<~SQL.squish, drafted_class.polymorphic_name)
          NOT EXISTS (
            SELECT 1 FROM #{drafted_class.quoted_table_name} drafts
            WHERE drafts.draft AND drafts.id = #{quoted_table_name}.#{attachable_name}_id
              AND #{quoted_table_name}.#{attachable_name}_type = ?
          )
        SQL
      end
    end
  end

  def attached_to_draft?
    type = self["#{self.class.attachable_name}_type"]
    return false if DRAFTED_CLASSES.exclude?(type)

    type.constantize.unscoped.exists?(id: self["#{self.class.attachable_name}_id"], draft: true)
  end
end
