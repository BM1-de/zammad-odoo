==============
Zammad Tickets
==============

|badge1| |badge2|

.. |badge1| image:: https://img.shields.io/badge/maturity-Alpha-red.png
    :target: https://odoo-community.org/page/development-status
    :alt: Alpha
.. |badge2| image:: https://img.shields.io/badge/licence-AGPL--3-blue.png
    :target: http://www.gnu.org/licenses/agpl-3.0-standalone.html
    :alt: License: AGPL-3

Shows the tickets a contact has in the `Zammad <https://zammad.org>`_ helpdesk: a smart
button *Tickets* on the contact form opens the list, read live from Zammad.
For a company, the tickets of all its contacts are shown.

Tickets are not copied into Odoo. Each time the list is opened, Odoo asks
Zammad and shows number, title, state, customer, owner and last change, with
a button to open the ticket in Zammad.

The Zammad side is the package ``OdooIntegration`` from the same repository; it
also links tickets to projects, tasks, quotations and invoices, which the
modules *Zammad Tickets for Projects/Sales/Invoices* show on those records.

**Table of contents**

.. contents::
   :local:

Configuration
=============

1. Install the package ``OdooIntegration`` in Zammad.
2. In Zammad, create an API token for an agent: *Profile → Token Access*,
   permission ``ticket.agent``. Odoo shows the tickets this agent may see.
3. In Odoo, go to *Settings → General Settings → Integrations → Zammad* and
   enter the Zammad URL and the token.

Usage
=====

Open a contact. The smart button *Tickets* shows how many tickets Zammad has
for it; click it for the list, and *Open in Zammad* to open a ticket.

Bug Tracker
===========

Bugs are tracked on `GitHub Issues <https://github.com/BM1-de/zammad-odoo/issues>`_.

Credits
=======

Authors
-------

* Baumgärtner Marketing GmbH

Contributors
------------

- Phillip Baumgärtner <baumgaertner@bm1.de>
