class Mitmachbox::Resources::WifiNetworks < Mitmachbox::Resources::Base
  # { "data" => [networks] } of one assignment (loan). The platform never
  # returns a password, only has_password.
  def list(assignment_id)
    client.get(base_path(assignment_id))
  end

  # password: nil is sent as JSON null and creates an open network.
  def create(assignment_id, ssid:, password:)
    client.post(base_path(assignment_id), body: { ssid:, password: })
  end

  # password: nil is sent as JSON null and turns the network into an open one.
  def update(assignment_id, id, password:)
    client.patch(member_path(assignment_id, id), body: { password: })
  end

  def delete(assignment_id, id)
    client.delete(member_path(assignment_id, id))
  end

  def reorder(assignment_id, ids)
    client.put("#{base_path(assignment_id)}/order", body: { ids: })
  end

  private

    def base_path(assignment_id)
      "/assignments/#{segment(assignment_id)}/wifi-networks"
    end

    def member_path(assignment_id, id)
      "#{base_path(assignment_id)}/#{segment(id)}"
    end
end
