class RemoveLegacyOfficerFromDeficiencyReports < ActiveRecord::Migration[7.2]
  # Polymorphic columns that can name an officer or an officer group as
  # responsible, by table.
  RESPONSIBLE_COLUMNS = {
    "deficiency_reports" => %w[responsible_type responsible_id],
    "deficiency_report_categories" => %w[default_responsible_type default_responsible_id],
    "deficiency_report_subcategories" => %w[default_responsible_type default_responsible_id],
    "registered_address_districts" => %w[
      default_deficiency_report_responsible_type default_deficiency_report_responsible_id
    ]
  }.freeze

  RESPONSIBLE_TABLES = {
    "DeficiencyReport::Officer" => "deficiency_report_officers",
    "DeficiencyReport::OfficerGroup" => "deficiency_report_officer_groups"
  }.freeze

  # The column was replaced by the polymorphic responsible in
  # 20241213122426_add_responsible_to_deficiency_report and is read nowhere,
  # but its foreign key kept officers of older reports from being removed.
  # Officers and groups removed before left their references behind: those
  # reports and defaults get no responsible, as a removal does from now on.
  def up
    remove_reference :deficiency_reports, :deficiency_report_officer, index: true, foreign_key: true
    release_removed_responsibles
    remove_removed_groups_from_report_profiles
  end

  def down
    add_reference :deficiency_reports, :deficiency_report_officer, index: true, foreign_key: true
  end

  private

    def release_removed_responsibles
      RESPONSIBLE_COLUMNS.each do |table, (type_column, id_column)|
        RESPONSIBLE_TABLES.each do |responsible_type, responsible_table|
          execute <<~SQL.squish
            UPDATE #{table}
            SET #{type_column} = NULL, #{id_column} = NULL
            WHERE #{type_column} = #{connection.quote(responsible_type)}
              AND NOT EXISTS (
                SELECT 1 FROM #{responsible_table} WHERE #{responsible_table}.id = #{table}.#{id_column}
              )
          SQL
        end
      end
    end

    # A profile left without groups would cover every report, so it is paused
    # until the desk limits it again.
    def remove_removed_groups_from_report_profiles
      execute <<~SQL.squish
        UPDATE deficiency_report_report_profiles
        SET officer_group_ids = ARRAY(
          SELECT group_id
          FROM unnest(officer_group_ids) WITH ORDINALITY AS listed(group_id, position)
          WHERE group_id IN (SELECT id FROM deficiency_report_officer_groups)
          ORDER BY position
        ),
        paused = paused OR NOT officer_group_ids && ARRAY(SELECT id::integer FROM deficiency_report_officer_groups)
        WHERE NOT officer_group_ids <@ ARRAY(SELECT id::integer FROM deficiency_report_officer_groups)
      SQL
    end
end
