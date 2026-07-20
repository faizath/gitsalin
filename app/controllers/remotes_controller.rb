# Add/remove destinations and test remote connectivity (PRD/01 FR-021/025/032).
class RemotesController < ApplicationController
  before_action :set_repository
  before_action :set_remote, only: %i[update destroy test]

  def create
    remote = Remote.new(owner_id: current_user._id, repository_id: @repository._id,
                        role: "destination", name: params.dig(:remote, :name).presence || "destination",
                        url: params.dig(:remote, :url),
                        credential_id: params.dig(:remote, :credential_id).presence)
    if remote.save
      @repository.destination_remote_ids = (@repository.destination_remote_ids + [remote._id]).uniq
      @repository.save
      redirect_to repository_path(@repository._id), notice: "Destination added."
    else
      redirect_to repository_path(@repository._id), alert: remote.errors.full_messages.to_sentence
    end
  end

  # Edit a destination's name, URL, and credential in place. Recompute transport
  # after the URL may have changed (Remote derives it only on initialize).
  def update
    @remote.name = params.dig(:remote, :name).presence || @remote.name.presence ||
                    (@remote.role == "source" ? "source" : "destination")
    @remote.url = params.dig(:remote, :url)
    @remote.credential_id = params.dig(:remote, :credential_id).presence
    @remote.transport = @remote.derive_transport
    if @remote.save
      redirect_to repository_path(@repository._id),
                  notice: "#{@remote.role == 'source' ? 'Source' : 'Destination'} updated."
    else
      redirect_to repository_path(@repository._id), alert: @remote.errors.full_messages.to_sentence
    end
  end

  def destroy
    @remote.destroy
    @repository.destination_remote_ids -= [@remote._id]
    @repository.save
    redirect_to repository_path(@repository._id), notice: "Destination removed."
  end

  # Lightweight ls-remote reachability check (PRD/01 FR-025).
  def test
    ok, message = RemoteTester.check(@remote)
    redirect_to repository_path(@repository._id),
                (ok ? :notice : :alert) => "#{@remote.name}: #{message}"
  end

  private

  def set_repository
    @repository = Repository.find(params[:repository_id])
    redirect_to dashboard_path, alert: "Repository not found." if @repository.nil? || @repository.owner_id != current_user._id
  end

  def set_remote
    @remote = Remote.find(params[:id])
    redirect_to repository_path(@repository._id), alert: "Remote not found." if @remote.nil? || @remote.repository_id != @repository._id
  end
end
