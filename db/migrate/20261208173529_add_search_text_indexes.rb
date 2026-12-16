class AddSearchTextIndexes < ActiveRecord::Migration[7.2]
  disable_ddl_transaction!

  TABLES = %i[
    admin_assets admin_images budget_investments deficiency_reports
    ideas legislation_processes legislation_proposals municipal_plans
    poll_questions polls projekts proposals offers
  ].freeze

  def change
    TABLES.each do |table|
      add_index(
        table, :search_text,
        using: :gin, opclass: :gin_trgm_ops, algorithm: :concurrently, if_not_exists: true
      )
    end

    add_index :offers, :tsv, using: :gin, algorithm: :concurrently, if_not_exists: true
  end
end
