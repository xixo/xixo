class PassesController < ApplicationController
  include Granted

  def create
    token = Pass.issue(grant, method: params[:method], path: params[:path])

    response.headers["Cache-Control"] = "no-store"
    render status: :created, json: { authorization: "#{Pass::SCHEME} #{token}", expires_at: grant.expires_at.iso8601 }
  rescue Pass::Refused => e
    render json: { error: e.message }, status: :unprocessable_entity
  rescue Masks::Client::Forbidden => e
    refuse(e)
  end
end
