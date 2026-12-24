class RemovePollIdIndexFromPollVoters < ActiveRecord::Migration[7.2]
  disable_ddl_transaction!

  def change
    remove_index(
      :poll_voters,
      column: :poll_id,
      name: "index_poll_voters_on_poll_id",
      algorithm: :concurrently,
      if_exists: true
    )
  end
end
