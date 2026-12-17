#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

# A print job: a label's lines for a label printer, or a picture (PNG) for either kind of printer. Queued until the
# printer's agent picks it up (printing), then printed or failed; one its agent never picks up expires
# (RedmineQboLabels::Settings.job_expiry), so it doesn't print long after it was asked for.
class LabelJob < ApplicationRecord
  STATUSES = %w[queued printing printed failed expired].freeze
  FINISHED = %w[printed failed expired].freeze
  MAX_LINES = 4
  MAX_LINE_LENGTH = 40
  MAX_COPIES = 10
  # A label the agent took but never reported on
  PRINTING_TIMEOUT = 2.minutes
  # Finished jobs are kept this long
  KEEP_FOR = 30.days
  # Pictures for receipt printers: PNGs this wide (dots: 72mm at 203 dpi) and at most this big
  RECEIPT_WIDTH = 576
  # Pictures for label printers: as wide as the 62mm roll (dots at 300 dpi), printed across it, and at most as
  # long as the longest label
  LABEL_WIDTH = 696
  LABEL_DPI = 300
  MAX_IMAGE_BYTES = 2.megabytes
  PNG_SIGNATURE = "\x89PNG\r\n\x1A\n".b

  belongs_to :label_printer
  belongs_to :user, optional: true

  serialize :lines, coder: JSON, type: Array

  validates :status, inclusion: { in: STATUSES }
  validates :copies, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: MAX_COPIES }
  validate :validate_lines, unless: :image?
  validate :validate_image, if: :image?
  validates :title, length: { maximum: 255 }

  before_validation :normalize_lines, on: :create, unless: :image?

  scope :recent, -> { order(created_at: :desc, id: :desc) }
  # For lists: everything but the pictures
  scope :without_image, -> { select(column_names - ['image']) }

  def finished?
    FINISHED.include?(status)
  end

  def image?
    image.present?
  end

  # Queues a picture, for other plugins: a black and white PNG, printed as it is and cut off. On a receipt printer
  # (e.g. redmine_qbo_tickets' key tickets) it's RECEIPT_WIDTH dots wide; on a label printer (e.g.
  # redmine_qbo_purchase_requests' shelf labels) LABEL_WIDTH dots wide, printed across the roll, and no taller
  # than the longest label (.max_label_image_height). The job can be followed with label_job_path (JSON, like the
  # Print label dialog does). Returns the job, saved unless it's invalid.
  #
  #   LabelJob.queue_image(printer: LabelPrinter.active.receipts.first, png: data, title: 'Key ticket: SMITH',
  #                        user: User.current, source_type: 'appointment', source_id: 12)
  def self.queue_image(printer:, png:, title:, user: User.current, copies: 1, source_type: nil, source_id: nil)
    title = title.to_s.squish.truncate(255)
    # The title is also its one line, for the lists (lines can't be empty)
    job = new(label_printer: printer, user: user, image: png.to_s.b, title: title, lines: [title],
              copies: copies, source_type: source_type, source_id: source_id&.to_s)
    job.save
    job
  end

  # The tallest picture a label printer takes (dots): the longest label (the plugin's settings)
  def self.max_label_image_height
    (RedmineQboLabels::Settings.max_length_in * LABEL_DPI).floor
  end

  # The next queued label for a printer, marked as printing, or nil. Lapsed jobs are expired first.
  def self.claim_next(printer)
    expire_lapsed
    transaction do
      job = printer.label_jobs.where(status: 'queued').order(:id).lock.first
      job&.update!(status: 'printing', claimed_at: Time.current)
      job
    end
  end

  # Queued jobs past their expiry, and printing jobs the agent never reported on; old finished jobs go
  def self.expire_lapsed
    now = Time.current
    where(status: 'queued').where(created_at: ...RedmineQboLabels::Settings.job_expiry.ago)
      .update_all(status: 'expired', finished_at: now, updated_at: now,
                  error: I18n.t(:text_qbo_labels_job_expired))
    where(status: 'printing').where(claimed_at: ...PRINTING_TIMEOUT.ago)
      .update_all(status: 'failed', finished_at: now, updated_at: now,
                  error: I18n.t(:text_qbo_labels_job_unconfirmed))
    where(created_at: ...KEEP_FOR.ago).delete_all
  end

  # The agent's report: printed (with the paper it used, from agents that say), or failed with why
  def finish!(printed:, error: nil, paper_mm: nil, pieces: nil)
    used = printed && paper_mm.present?
    transaction do
      update!(status: printed ? 'printed' : 'failed', finished_at: Time.current,
              error: printed ? nil : error.to_s.truncate(1000).presence || I18n.t(:text_qbo_labels_job_failed),
              paper_mm: used ? paper_mm.to_i : nil, pieces: used ? pieces.to_i : nil)
      label_printer.paper_used!(paper_mm: paper_mm, pieces: pieces) if used
    end
  end

  # What the agent needs to print it: a label's lines, or a picture (base64 PNG)
  def to_agent_json
    return { id: id, image: Base64.strict_encode64(image), copies: copies } if image?

    {
      id: id, lines: lines, copies: copies,
      max_length_mm: RedmineQboLabels::Settings.max_length_mm,
      min_length_mm: RedmineQboLabels::Settings.min_length_mm
    }
  end

  # What it printed, for the lists: the label's lines, or the picture's title (works without loading the
  # picture, see .without_image)
  def description_lines
    lines.presence || [title.presence || I18n.t(:label_qbo_labels_image)]
  end

  def status_label
    I18n.t("label_qbo_labels_status_#{status}")
  end

  def source
    RedmineQboLabels::LabelSource.find(source_type, source_id) if source_type.present?
  end

  private

  def normalize_lines
    self.lines = Array(lines).map { |line| line.to_s.squish }
    self.lines = lines.map(&:upcase) if RedmineQboLabels::Settings.uppercase?
    self.lines = lines.reject(&:blank?)
  end

  # A PNG of the receipt's width on a receipt printer, or of the roll's width (and no longer than the longest
  # label) on a label printer
  def validate_image
    if image.bytesize > MAX_IMAGE_BYTES || !image.b.start_with?(PNG_SIGNATURE)
      errors.add(:base, :qbo_labels_invalid_image)
    elsif label_printer.nil? || label_printer.receipt?
      errors.add(:base, :qbo_labels_image_width, count: RECEIPT_WIDTH) if png_width != RECEIPT_WIDTH
    elsif png_width != LABEL_WIDTH
      errors.add(:base, :qbo_labels_image_width, count: LABEL_WIDTH)
    elsif png_height.to_i > self.class.max_label_image_height
      errors.add(:base, :qbo_labels_image_too_long, count: RedmineQboLabels::Settings.max_length_in)
    end
  end

  # The width and height in a PNG's header (IHDR, right after the signature)
  def png_width
    image.b.byteslice(16, 4)&.unpack1('N')
  end

  def png_height
    image.b.byteslice(20, 4)&.unpack1('N')
  end

  def validate_lines
    if label_printer&.receipt?
      errors.add(:base, :qbo_labels_lines_need_label_printer)
    elsif lines.blank?
      errors.add(:base, :qbo_labels_no_text)
    elsif lines.size > MAX_LINES || lines.any? { |line| line.length > MAX_LINE_LENGTH }
      errors.add(:base, :qbo_labels_text_too_long, count: MAX_LINE_LENGTH)
    end
  end
end
