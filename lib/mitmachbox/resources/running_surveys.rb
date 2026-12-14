# The open surveys of the whole organisation with their counts and boxes
# (instance overview). Read tolerantly: the caller ignores unknown keys.
class Mitmachbox::Resources::RunningSurveys < Mitmachbox::Resources::Base
  def find
    client.get("/running-surveys")
  end
end
