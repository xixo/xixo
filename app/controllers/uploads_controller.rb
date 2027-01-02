class UploadsController < ApplicationController
  include Granted

  def create
    file = params[:file]

    return unusable("no file was sent") unless file.respond_to?(:original_filename)

    landed = Intake.write!(
      path: params[:path].presence || file.original_filename,
      body: file.tempfile,
      unique: true,
      grant: grant,
      destination: destination
    )

    return already_there(landed.feed) if landed.duplicate

    render status: :accepted, json: {
      feed_id: landed.feed.id,
      type: landed.feed.type,
      mime: landed.staged.mime,
      path: landed.staged.path,
      analysis_id: landed.analysis.id
    }
  rescue Intake::Unusable => e
    unusable(e.message)
  end

def start
  opened = Intake.open!(path: params[:path], size: params[:size], mime: params[:mime], digest: params[:sha256],
                        grant: grant, destination: destination, parts: ActiveModel::Type::Boolean.new.cast(params[:parts]))

  return render(json: { direct: false }) if opened.nil?
  return already_there(opened.feed) if opened.is_a?(Intake::Landed)

  render status: :created, json: { direct: true, id: opened.token, expires_at: opened.expires_at.iso8601 }.merge(opened.offer)
rescue Intake::Unusable, Resource::Refused => e
  unusable(e.message)
rescue Resource::Failed => e
  render json: { error: Redaction.scrub(e.message) }, status: :bad_gateway
end

def part
  upload = DirectUpload.open_to(grant, params[:id]) or return head :not_found

  render json: upload.part(params[:number])
rescue Resource::Refused => e
  unusable(e.message)
end

def abandon
  upload = DirectUpload.open_to(grant, params[:id]) or return head :not_found
  upload.give_up!

  head :no_content
end

def finish
  upload = DirectUpload.open_to(grant, params[:id]) or return head :not_found
  arrived = Intake.close!(upload)

  render status: :accepted, json: {
    feed_id: arrived.feed.id,
    type: arrived.feed.type,
    mime: arrived.reference.mime,
    path: upload.path,
    analysis_id: arrived.analysis.id
  }
rescue Intake::Unusable => e
  unusable(e.message)
rescue Resource::Failed => e
  render json: { error: Redaction.scrub(e.message) }, status: :bad_gateway
end

  private

    def authorize
      super && grant.permit!("xixo:catalog:write")
    rescue Grant::Denied => e
      refuse(Masks::Client::InvalidToken.new(e.message))
    end

    def destination
      return nil if params[:resource].blank?

      stores = Resource.visible_to(grant).stores
      named = params[:resource].to_s

      stores.find_by(key: named) || (named.match?(/\A\d+\z/) && stores.find_by(id: named)) ||
        raise(Intake::Unusable, "#{named} is not a place an upload can go")
    end

    def already_there(feed)
      held = feed.reference || feed.staged

      render status: :ok, json: {
        duplicate: true,
        feed_id: feed.id,
        twin: held&.path || feed.title
      }
    end

    def unusable(message)
      render json: { error: message }, status: :unprocessable_entity
    end
end
