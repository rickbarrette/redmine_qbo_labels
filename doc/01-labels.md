# Part labels

Part labels show the customer's last name and the PO number the parts were ordered with, in big letters that can be read from across the shop. Every part is labeled as soon as it's received and checked against the estimate ([Receive & Label Parts](sop:Sales#Step%206:%20Receive%20&%20Label%20Parts)).

```
┌──────────────────────┐
│ SMITH                │
│ E1234                │
└──────────────────────┘
```

## Printing a label

* **Print label** in the top-right actions of a work order, estimate or invoice fills the label in from it.
* The **Labels** section in the sidebar works on every page. It fills the label in from the customer, estimate, invoice, appointment or work order you're looking at. Anywhere else it's blank, ready to type.

Before printing you can change either line and pick how many copies (up to 10). The preview shows the label exactly as it will print.

## The PO number

* **E** + the estimate number, such as E1234
* **I** + the invoice number
* **W** + the work order number

When there's a customer, the PO number box offers their latest estimates, invoices and open work orders.

## Printing from anywhere

Labels print from a phone or from home: Redmine queues the label and the print agent next to the printer picks it up within a couple of seconds.

## If a label doesn't print

The print dialog follows the label until it's printed, or says why not:

* **Sent, waiting for the printer**: the agent hasn't picked it up yet.
* **The printer's agent is offline**: the label waits a few minutes for it to come back. If it doesn't, the label shows **Not printed** and is dropped, so it doesn't print hours later.
* **The printer reported an error**: for example no labels in the printer, the cover is open, or the printer wasn't found. Fix it and print again.
* **Lost contact with Redmine**: check the printer before printing again, so you don't get two.
