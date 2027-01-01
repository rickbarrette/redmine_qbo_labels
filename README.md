# Redmine QBO Labels

Prints part labels on a Brother QL label printer from Redmine: the customer's last name and the PO number parts are ordered with, in big bold letters that can be read from across the shop.

```
┌──────────────────────┐
│ SMITH                │
│ E1234                │
└──────────────────────┘
```

* **Where**: **Print label** in the top-right actions of an issue, an estimate or an invoice ([redmine_qbo](https://github.com/rickbarrette/redmine_qbo)), and in the sidebar's **Labels** section on every page. The sidebar's fills the label in from the page: a customer (their name), an estimate, an invoice, an appointment ([redmine_qbo_calendar](https://github.com/rickbarrette/redmine_qbo_calendar): its customer and estimate) or a work order; anywhere else it's a blank label to type.
* **What**: the customer's last name (their family name in QuickBooks; a business's whole name) and the PO number: **E** + estimate number, **I** + invoice number, **W** + work order (issue) number. When there's a customer, the PO number field offers their latest estimates, invoices and open work orders to pick from. Both lines can be changed before printing, with a preview of the label as it will print, and up to 10 copies.
* **Size**: labels run along a 62mm (2.4in) continuous roll (e.g. DK-2205) and are only as long as their text needs, up to 4in (both lengths can be changed). Each line gets the biggest letters that fit; a long name gets smaller letters, and the PO number stays big.
* **From anywhere**: Redmine never talks to the printer. A small **print agent** on the printer's network ([redmine_qbo_label_agent](https://github.com/rickbarrette/redmine_qbo_label_agent)) asks Redmine for labels every 2 seconds and prints them, so labels print from a phone or from home, without knowing the printer's address. The agent finds the printer on its network by itself; when there are several, pick one by editing the printer under Administration » Label printers (print agent 2027.01.0).

The print dialog follows the label until it's printed, or says why it wasn't (no labels in the printer, cover open, printer not found). A label the agent doesn't pick up within 10 minutes (it's offline) is dropped, so it doesn't print hours later.

## Receipt printers

A printer can also be a **receipt printer** (Star TSP100III, 80mm, e.g. TSP143IIILAN): choose *Receipt printer* as its type. Receipt printers aren't offered for labels; they print the pictures other plugins send them, e.g. [redmine_qbo_tickets](https://github.com/rickbarrette/redmine_qbo_tickets)' key tickets, through the same print agent (with `PRINTER_TYPE: star`). The Label printers page shows them with their status and what they printed.

### For other plugins

```ruby
printer = LabelPrinter.active.receipts.sorted.first
job = LabelJob.queue_image(printer: printer, png: png_data, title: 'Key ticket: SMITH',
                           user: User.current, copies: 1, source_type: 'appointment', source_id: 12)
job.persisted? # else job.errors
```

The picture is a PNG 576 dots wide (72mm at 203 dpi), black and white, up to 2 MB; it's printed as it is and cut off.

Label printers take pictures too (e.g. [redmine_qbo_purchase_requests](https://github.com/rickbarrette/redmine_qbo_purchase_requests)' shelf labels): a PNG 696 dots wide (the 62mm roll at 300 dpi), printed across the roll as it is, and no longer than the longest label (`LabelJob.max_label_image_height`, 1200 dots for 4in). Use `LabelPrinter.active.labels`. They need print agent 2026.12.0 or later.

Follow the job by its status (`queued`, `printing`, `printed`, `failed`, `expired`), as `label_job_path` does for labels.

## Paper

**Administration » Label printers » Paper usage** counts each printer's rolls, so you know how fast a shop goes
through paper and when the next roll is due (print agent 2026.12.1 or later):

* **Rolls running out and coming back.** The agent checks the printer every minute (every 10 seconds while it's out)
  and says whether paper is in, low (Star printers with a near-end sensor) or out. Paper back after running out is
  a new roll, counted by itself. Press **New roll** for a roll changed before it ran out, or on a printer that
  doesn't answer status requests.
* **Paper per job.** The agent reports the paper each printed job used: a label's length plus the roll's feed
  margins (about 3mm before and after), a die-cut label with its gap, a receipt's length (without the feed to the
  cutter). Each printer keeps the paper on its current roll and in all, and a row a day kept for good (labels go
  after 30 days).
* **Estimates.** A roll's length is the nominal one from the settings until rolls run out; then it's the average
  paper counted on the last 5 that did, so it tunes itself to what the agent counts. From that and the last 30
  days' printing: how far through the roll the printer is, when it runs out, and rolls a month. A month-by-month
  table gives jobs, pieces, paper and new rolls.

The same figures are JSON at `/label_printers/paper.json` (an administrator's API key, with the REST API on), and
from `bundle exec rake redmine_qbo_labels:paper RAILS_ENV=production` on one line, for scripts.

## Staff guide

A how-to guide for shop staff is in [doc/](doc/). redmine_qbo's `{{qbo_doc_index}}` wiki macro lists its pages with redmine_qbo's own, and each opens in the project's wiki.

## Requirements

* Redmine 7
* redmine_qbo 2026.11.0 or later (2026.11.19 or later for **Print label** on invoices)
* A Brother QL printer on the network (made for the QL-820NWB) and a computer on the same network that runs Docker, for the print agent

## Screenshots

All names and figures are made up.

<table>
<tr><td width="50%"><img src="Screenshots/dialog_issue.png" alt="Print label on a work order, with a preview of the label"><br><sub>Print label on a work order, with a preview of the label</sub></td><td width="50%"><img src="Screenshots/dialog_customer.png" alt="Print label from the sidebar on a customer's page"><br><sub>Print label from the sidebar on a customer's page</sub></td></tr>
<tr><td width="50%"><img src="Screenshots/printers.png" alt="Label printers and their print agents, with recent labels"><br><sub>Label printers and their print agents, with recent labels</sub></td><td width="50%"><img src="Screenshots/settings.png" alt="Label and print agent settings"><br><sub>Label and print agent settings</sub></td></tr>
</table>

## Installation

```
cd /path/to/redmine/plugins
git clone https://github.com/rickbarrette/redmine_qbo_labels.git
cd ..
bundle exec rake redmine:plugins:migrate
```

Restart Redmine, then:

1. **Administration » Label printers » New label printer**: give it a name (e.g. *Parts room*). The next page shows the print agent's token, once, and a Docker Compose file with it filled in.
2. Run the print agent on a computer on the printer's network with that file (see the agent's README). Within a few seconds the printer shows as **Online** on the Label printers page, with the printer the agent found.
3. **Administration » Roles and permissions**: give the roles that print labels **Print labels**. Estimates and invoices also need redmine_qbo's **View customers** (or **Write estimates** / **Write invoices**); issues need to be visible to the user.

With more than one printer, the print dialog asks which one.

## Settings

**Administration » Plugins » Redmine QBO Labels plugin » Configure**:

* **Label length**: the shortest and longest label, in inches (default 1 to 4).
* **Capital letters**: print the lines in capitals (default on).
* **Check for labels every**: how often the agents ask Redmine for labels (default 2 seconds; they pick up a change within a poll).
* **Give up on a label after**: how long a label waits for an offline agent (default 10 minutes).
* **Label roll** / **Receipt roll**: a new roll's length in metres, used until rolls that run out give a measured
  one (defaults: 30.48 for a 100ft DK-2205 roll, 70.1 for a 3 1/8in x 230ft receipt roll).
* **Log label printer requests**: the agents' polls and the print dialog's status checks are left out of the Redmine log, since they come every couple of seconds. Turn this on to see them (and what each poll handed out) while debugging, and off when done. Warnings (such as an agent with a wrong token) and errors are always logged.

## How it works

* `LabelJob`: a label waiting for its printer (*queued*), taken by the agent (*printing*), then *printed*, *failed* (with the printer's error) or *not printed* (expired). Labels are kept 30 days; the latest 50 are on the Label printers page.
* `LabelPrinter`: a printer and its agent's token (only a SHA-256 digest is stored), and what the agent last said about itself and the printer.
* The agent's API (`LabelAgentController`), with the token as `Authorization: Bearer <token>`:
  * `POST /label_agent/poll` `{ "agent": { "version", "printer_model", "printer_address", "printer_status", "paper", "printer_fixed", "printer", "printers": [{ "id", "name", "host" }], "searching" } }` (agent optional; `searching`: no jobs yet, it has just started; `printers`: what it found on its network, `printer`: the one it uses; `paper`: `ok`, `low`, `out` or `unknown`) returns `{ "job": { "id", "lines", "copies", "min_length_mm", "max_length_mm" } | null, "poll_seconds", "printer" }` (`printer`: the one to use, picked here or used last)
  * `POST /label_agent/jobs/:id/result` `{ "status": "printed" | "failed", "error": "...", "paper_mm", "pieces" }` (the paper a printed job used)
* `LabelPaperEvent` (rolls out, low, loaded, replaced), `LabelPrintDay` (printing per printer per day) and `LabelPaperUsage` (the figures).
* The label is drawn by the agent; the print dialog draws its preview the same way, with the same font (`assets/javascripts/qbo_labels.js` and the agent's `label_agent/label.py`; keep them in step).

The label font is DejaVu Sans Bold, cut down to Latin letters (see `assets/fonts/LICENSE`).

## Hooks

Hook|Context|Use
---|---|---
`:view_qbo_estimate_contextual`, `:view_qbo_invoice_contextual` (redmine_qbo)|estimate/invoice id|**Print label** on estimates and invoices
`:view_issues_show_details_bottom`|issue|**Print label** on issues (moved into the issue's actions by script, as Redmine has no hook there)
`:view_layouts_base_sidebar`|controller|The sidebar's **Labels** section, filled in from the page's customer, estimate, invoice, appointment or work order

## Tests

```
bundle exec rake redmine:plugins:test NAME=redmine_qbo_labels
```

The tests need redmine_qbo installed, and so a MySQL database.

## License

MIT, see LICENSE.
