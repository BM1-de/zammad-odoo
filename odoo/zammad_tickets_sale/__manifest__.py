# Copyright 2026 Baumgärtner Marketing GmbH
# License AGPL-3.0 or later (https://www.gnu.org/licenses/agpl).
{
    "name": "Zammad Tickets for Sales",
    "summary": "Smart button with the Zammad tickets linked to a quotation or sales order",
    "version": "19.0.1.0.0",
    "category": "Sales/Sales",
    "website": "https://github.com/BM1-de/zammad-odoo",
    "author": "Baumgärtner Marketing GmbH",
    "maintainers": ["bm1-phillip"],
    "license": "AGPL-3",
    "development_status": "Alpha",
    "depends": ["sale", "zammad_tickets"],
    "data": ["views/sale_order_views.xml"],
    "installable": True,
    "auto_install": True,
}
