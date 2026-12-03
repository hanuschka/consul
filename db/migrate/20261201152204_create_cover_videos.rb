class CreateCoverVideos < ActiveRecord::Migration[7.2]
  def change
    create_table :cover_videos do |t|
      t.references :cover_videoable, polymorphic: true, index: true
      t.references :user, index: true
      t.string :status, null: false, default: "processing"

      t.timestamps
    end
  end
end
