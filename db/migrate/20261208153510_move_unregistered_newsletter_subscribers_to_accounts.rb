class MoveUnregisteredNewsletterSubscribersToAccounts < ActiveRecord::Migration[7.2]
  def up
    execute <<~SQL
      UPDATE users
      SET newsletter = TRUE
      FROM unregistered_newsletter_subscribers subscribers
      WHERE subscribers.confirmed IS TRUE
        AND subscribers.email = LOWER(TRIM(users.email))
        AND users.confirmed_at IS NOT NULL
        AND users.erased_at IS NULL
        AND users.hidden_at IS NULL
        AND users.guest IS NOT TRUE
    SQL

    execute <<~SQL
      DELETE FROM unregistered_newsletter_subscribers subscribers
      USING users
      WHERE subscribers.email = LOWER(TRIM(users.email))
        AND users.confirmed_at IS NOT NULL
        AND users.erased_at IS NULL
        AND users.hidden_at IS NULL
        AND users.guest IS NOT TRUE
    SQL
  end

  def down
  end
end
