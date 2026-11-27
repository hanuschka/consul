class Mitmachbox::Resources::Windows < Mitmachbox::Resources::Base
  # { "data" => [windows] } of one deployment.
  def list(deployment_id)
    client.get(base_path(deployment_id))
  end

  def create(deployment_id, attributes)
    client.post(base_path(deployment_id), body: attributes)
  end

  def update(deployment_id, window_id, attributes)
    client.patch(member_path(deployment_id, window_id), body: attributes)
  end

  def delete(deployment_id, window_id)
    client.delete(member_path(deployment_id, window_id))
  end

  private

    def base_path(deployment_id)
      "/deployments/#{segment(deployment_id)}/windows"
    end

    def member_path(deployment_id, window_id)
      "#{base_path(deployment_id)}/#{segment(window_id)}"
    end
end
