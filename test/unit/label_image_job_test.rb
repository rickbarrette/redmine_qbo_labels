#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

require File.expand_path('../test_helper', __dir__)

# Receipt printers and the pictures other plugins queue on them (LabelJob.queue_image)
class LabelImageJobTest < ActiveSupport::TestCase
  include QboLabelsTestHelper
  fixtures :users

  def setup
    @receipt, = create_printer(name: 'Front desk', kind: 'receipt')
    @label, = create_printer(name: 'Parts room')
  end

  def test_printer_kinds
    assert @receipt.receipt?
    assert_not @label.receipt?
    assert_equal [@receipt], LabelPrinter.receipts.to_a
    assert_equal [@label], LabelPrinter.labels.to_a
    assert_not LabelPrinter.new(name: 'X', kind: 'fax', token_digest: 'x').valid?
    assert_equal 'label', LabelPrinter.new.kind
  end

  def test_queue_image_saves_a_picture_job
    job = LabelJob.queue_image(printer: @receipt, png: png, title: 'Key ticket: SMITH', user: User.find(2),
                               source_type: 'appointment', source_id: 12)
    assert job.persisted?, job.errors.full_messages.inspect
    job.reload
    assert job.image?
    assert_equal png, job.image
    assert_equal ['Key ticket: SMITH'], job.lines
    assert_equal ['Key ticket: SMITH'], job.description_lines
    assert_equal '12', job.source_id
    assert_equal 'queued', job.status
  end

  def test_receipt_pictures_dont_fit_a_label_printer
    job = LabelJob.queue_image(printer: @label, png: png, title: 'Ticket')
    assert_not job.persisted?
    assert_includes job.errors.full_messages.join, '696 dots wide'
  end

  def test_label_printers_take_roll_wide_pictures_up_to_the_longest_label
    job = LabelJob.queue_image(printer: @label, png: png(width: 696, height: 300), title: 'Shelf label: Brake cleaner',
                               source_type: 'purchase_label', source_id: 3)
    assert job.persisted?, job.errors.full_messages.inspect
    assert_equal 1200, LabelJob.max_label_image_height # 4in at 300 dpi
    too_long = LabelJob.queue_image(printer: @label, png: png(width: 696, height: 1201), title: 'X')
    assert_not too_long.persisted?
    assert_includes too_long.errors.full_messages.join, 'longest label'
    # ... and roll-wide pictures don't fit a receipt printer
    assert_not LabelJob.queue_image(printer: @receipt, png: png(width: 696, height: 300), title: 'X').persisted?
  end

  def test_labels_print_only_on_label_printers
    job = LabelJob.new(label_printer: @receipt, lines: %w[SMITH E1234])
    assert_not job.valid?
    assert_includes job.errors.full_messages.join, 'label printer'
  end

  def test_pictures_must_be_pngs_of_the_receipt_width
    assert_not LabelJob.queue_image(printer: @receipt, png: 'not a picture', title: 'X').persisted?
    assert_not LabelJob.queue_image(printer: @receipt, png: png(width: 400), title: 'X').persisted?
    big = png + ('x' * LabelJob::MAX_IMAGE_BYTES)
    assert_not LabelJob.queue_image(printer: @receipt, png: big, title: 'X').persisted?
  end

  def test_agent_json_carries_the_picture
    job = LabelJob.queue_image(printer: @receipt, png: png, title: 'Ticket', copies: 2)
    json = job.to_agent_json
    assert_equal png, Base64.strict_decode64(json[:image])
    assert_equal 2, json[:copies]
    assert_nil json[:lines]
  end

  def test_lists_leave_out_the_picture
    LabelJob.queue_image(printer: @receipt, png: png, title: 'Ticket')
    job = LabelJob.recent.without_image.first
    assert_equal ['Ticket'], job.description_lines
    assert_not job.has_attribute?(:image)
  end
end
