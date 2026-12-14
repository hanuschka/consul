class AddSearchTextToSearchableTables < ActiveRecord::Migration[7.2]
  TABLES = %i[
    admin_assets admin_images budget_investments deficiency_reports
    ideas legislation_processes legislation_proposals municipal_plans
    poll_questions polls projekts proposals offers
  ].freeze

  def change
    TABLES.each do |table|
      add_column table, :search_text, :text
    end

    add_column :offers, :tsv, :tsvector
  end
end
