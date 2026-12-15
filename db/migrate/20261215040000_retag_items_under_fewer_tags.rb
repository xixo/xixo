class RetagItemsUnderFewerTags < ActiveRecord::Migration[8.1]
  def up
    RetagFeedsJob.set(wait: 10.minutes).perform_later
  end

  def down
  end
end
