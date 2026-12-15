require "rails_helper"
require Rails.root.join("db/migrate/20261204210000_remove_help_content_blocks_of_the_lists")

describe RemoveHelpContentBlocksOfTheLists do
  let(:connection) { ActiveRecord::Base.connection }

  def insert(key, locale: "de", name: "custom", projekt_id: nil, body: "<p>Text</p>")
    connection.execute(<<~SQL)
      DELETE FROM site_customization_content_blocks
      WHERE name = #{connection.quote(name)} AND key = #{connection.quote(key)}
        AND locale = #{connection.quote(locale)} AND projekt_id IS NULL
    SQL

    id = connection.select_value(<<~SQL)
      INSERT INTO site_customization_content_blocks (name, key, locale, projekt_id, created_at, updated_at)
      VALUES (#{connection.quote(name)}, #{connection.quote(key)}, #{connection.quote(locale)},
              #{connection.quote(projekt_id)}, NOW(), NOW())
      RETURNING id
    SQL

    %w[de en].each do |language|
      connection.execute(<<~SQL)
        INSERT INTO site_customization_content_block_translations
          (site_customization_content_block_id, locale, body, created_at, updated_at)
        VALUES (#{id}, #{connection.quote(language)}, #{connection.quote(body)}, NOW(), NOW())
      SQL
    end

    id
  end

  def migrate
    ActiveRecord::Migration.suppress_messages { described_class.new.up }
  end

  def blocks(ids)
    connection.select_values(
      "SELECT id FROM site_customization_content_blocks WHERE id IN (#{ids.join(", ")}) ORDER BY id"
    )
  end

  def translations(ids)
    connection.select_value(<<~SQL)
      SELECT COUNT(*) FROM site_customization_content_block_translations
      WHERE site_customization_content_block_id IN (#{ids.join(", ")})
    SQL
  end

  it "removes the four help blocks with their texts in every language" do
    ids = described_class::KEYS.flat_map { |key| [insert(key), insert(key, locale: "en")] }

    migrate

    expect(blocks(ids)).to be_empty
    expect(translations(ids)).to eq 0
  end

  it "keeps every other block" do
    projekt = create(:projekt)
    kept = [
      insert("polls_welcome"),
      insert("home_page_1"),
      insert("polls_help", projekt_id: projekt.id),
      insert("polls_help", name: "footer")
    ]

    migrate

    expect(blocks(kept)).to eq kept.sort
    expect(translations(kept)).to eq 8
  end

  it "runs on an instance that never had the blocks" do
    keys = described_class::KEYS.map { |key| connection.quote(key) }.join(", ")
    connection.execute("DELETE FROM site_customization_content_blocks WHERE key IN (#{keys})")

    expect { migrate }.not_to raise_error
  end
end
