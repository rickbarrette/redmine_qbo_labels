# Part labels

Part labels show the customer's last name and the PO number the parts were ordered with, in big letters that can be read from across the shop.

<div style="border:3px solid;border-radius:8px;padding:8px 20px;max-width:260px;font-family:sans-serif;font-weight:bold;font-size:2.2em;line-height:1.2">SMITH<br>E1234</div>

## Printing a label

* **Print label** fills the label in from a work order, estimate or invoice. On a work order it's in the top-right actions; on an estimate or invoice it's in the **Actions** menu (the **⋯** under the title).
* The **Labels** section in the sidebar works on every page. It fills the label in from the customer, estimate, invoice or work order you're looking at. Anywhere else it's blank, ready to type.

Before printing you can change either line and pick how many copies (up to 10). The preview shows the label exactly as it will print.

## The PO number

| PO number | For |
|--|--|
| **E**1234 | estimate 1234 |
| **I**1234 | invoice 1234 |
| **W**1234 | work order 1234 |

When there's a customer, the PO number box offers their latest estimates, invoices and open work orders.

## Printing from anywhere

Labels print from a phone or from home: Redmine queues the label and the print agent next to the printer picks it up within a couple of seconds.

## If a label doesn't print

The print dialog follows the label until it's printed, or says why not:

| The dialog says | What it means |
|--|--|
| **Sent, waiting for the printer** | The agent hasn't picked it up yet. |
| **The printer's agent is offline** | The label waits a few minutes for it to come back. If it doesn't, the label shows **Not printed** and is dropped, so it doesn't print hours later. |
| **The printer reported an error** | For example no labels in the printer, the cover is open, or the printer wasn't found. Fix it and print again. |
| **Lost contact with Redmine** | Check the printer before printing again, so you don't get two. |

## When a roll runs out

Put a new roll in and close the cover. The printer says it has paper again, and Redmine counts the new roll by
itself. If you change a roll **before** it runs out (or swap to a different size), tell an administrator, who
presses **New roll** for that printer, so the count stays right.

