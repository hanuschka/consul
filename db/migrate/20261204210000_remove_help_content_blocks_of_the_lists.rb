# The lists of proposals, polls, debates and deficiency reports no longer show a help
# block below them. Its content blocks are removed with their texts in every language,
# so the backend does not offer a text for editing that appears nowhere.
class RemoveHelpContentBlocksOfTheLists < ActiveRecord::Migration[7.2]
  KEYS = %w[proposals_help polls_help debates_help deficiency_reports_help].freeze

  def up
    execute <<~SQL
      DELETE FROM site_customization_content_block_translations
      WHERE site_customization_content_block_id IN (#{help_blocks})
    SQL

    execute <<~SQL
      DELETE FROM site_customization_content_blocks
      WHERE id IN (#{help_blocks})
    SQL
  end

  # The texts are gone and cannot be brought back.
  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

    def help_blocks
      keys = KEYS.map { |key| connection.quote(key) }.join(", ")

      <<~SQL
        SELECT id FROM site_customization_content_blocks
        WHERE name = 'custom' AND key IN (#{keys})
          AND projekt_id IS NULL AND newsletter_id IS NULL
      SQL
    end
end
