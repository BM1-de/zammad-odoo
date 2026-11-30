Shows the tickets a contact has in the [Zammad](https://zammad.org) helpdesk: a smart
button *Tickets* on the contact form opens the list, read live from Zammad.
For a company, the tickets of all its contacts are shown.

Tickets are not copied into Odoo. Each time the list is opened, Odoo asks
Zammad and shows number, title, state, customer, owner and last change, with
a button to open the ticket in Zammad.

The Zammad side is the package `OdooIntegration` from the same repository; it
also links tickets to projects, tasks, quotations and invoices, which the
modules *Zammad Tickets for Projects/Sales/Invoices* show on those records.
