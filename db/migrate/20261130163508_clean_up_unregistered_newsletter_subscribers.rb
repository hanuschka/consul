class CleanUpUnregisteredNewsletterSubscribers < ActiveRecord::Migration[7.2]
  def up
    execute <<~SQL
      DELETE FROM unregistered_newsletter_subscribers
      WHERE confirmed IS NOT TRUE
        AND created_at < NOW() - INTERVAL '14 days'
    SQL

    execute <<~SQL
      DELETE FROM unregistered_newsletter_subscribers
      WHERE id IN (
        SELECT id FROM (
          SELECT id,
                 ROW_NUMBER() OVER (
                   PARTITION BY LOWER(TRIM(email))
                   ORDER BY confirmed IS TRUE DESC, created_at ASC, id ASC
                 ) AS position
          FROM unregistered_newsletter_subscribers
        ) ranked
        WHERE ranked.position > 1
      )
    SQL

    execute <<~SQL
      UPDATE unregistered_newsletter_subscribers
      SET email = LOWER(TRIM(email))
      WHERE email <> LOWER(TRIM(email))
    SQL

    add_index :unregistered_newsletter_subscribers, :email, unique: true,
              if_not_exists: true
  end

  def down
    remove_index :unregistered_newsletter_subscribers, :email, if_exists: true
  end
end
