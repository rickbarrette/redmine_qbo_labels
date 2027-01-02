# Redmine QBO Labels

> **No longer updated here.** Version 2027.01.1 and later need redmine_print_agents, which isn't public, so they won't run without it. The last version that works on its own is [2027.01.0](https://github.com/rickbarrette/redmine_qbo_labels/tree/2027.01.0): after cloning, run `git checkout 2027.01.0`.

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
* **From anywhere**: Redmine never talks to the printer. A small **print agent** on the printer's network asks Redmine for labels every 2 seconds and prints them, so labels print from a phone or from home. The agents, their printers and the print queue are in [redmine_print_agents](https://gitea.rickbarrette.org/wrenchinu/redmine_print_agents).

The print dialog follows the label until it's printed, or says why it wasn't (no labels in the printer, cover open, printer not found). A label the agent doesn't pick up within 10 minutes (it's offline) is dropped, so it doesn't print hours later.

## Staff guide

A how-to guide for shop staff is in [doc/](doc/). redmine_qbo's `{{qbo_doc_index}}` wiki macro lists its pages with redmine_qbo's own, and each opens in the project's wiki.

## Requirements

* Redmine 7
* redmine_qbo 2026.11.0 or later (2026.11.19 or later for **Print label** on invoices)
* [redmine_print_agents](https://gitea.rickbarrette.org/wrenchinu/redmine_print_agents) 2027.01.0 or later
* A Brother QL printer on the network (made for the QL-820NWB) and a computer on the same network that runs Docker, for the print agent

## Screenshots

All names and figures are made up.

<table>
<tr><td width="50%"><img src="Screenshots/dialog_issue.png" alt="Print label on a work order, with a preview of the label"><br><sub>Print label on a work order, with a preview of the label</sub></td><td width="50%"><img src="Screenshots/dialog_customer.png" alt="Print label from the sidebar on a customer's page"><br><sub>Print label from the sidebar on a customer's page</sub></td></tr>
</table>

## Installation

```
cd /path/to/redmine/plugins
git clone https://github.com/rickbarrette/redmine_qbo_labels.git
cd ..
bundle exec rake redmine:plugins:migrate
```

Restart Redmine, then:

1. Set up a print agent and press **Use for labels** on the printer it finds (**Administration » Print agents**, see [redmine_print_agents](https://gitea.rickbarrette.org/wrenchinu/redmine_print_agents)).
2. **Administration » Roles and permissions**: give the roles that print labels **Print labels**. Estimates and invoices also need redmine_qbo's **View customers** (or **Write estimates** / **Write invoices**); issues need to be visible to the user.

With more than one printer, the print dialog asks which one.

## Settings

**Administration » Plugins » Redmine QBO Labels plugin » Configure**:

* **Capital letters**: print the lines in capitals (default on).

The shortest and longest label, how long a label waits for an agent that's offline, and the rest about printing are in redmine_print_agents' settings.

## How it works

* Labels are `PrintJob`s on redmine_print_agents' label printers. The print dialog follows one at `label_job_path`.
* The label is drawn by the agent; the print dialog draws its preview the same way, with the same font (`assets/javascripts/qbo_labels.js` and the agent's `print_agent/label.py`; keep them in step).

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
