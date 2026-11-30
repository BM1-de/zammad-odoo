# Copyright 2026 Baumgärtner Marketing GmbH
# License AGPL-3.0 or later (https://www.gnu.org/licenses/agpl).

from odoo import api, fields, models

from .zammad_ticket import COUNT_TIMEOUT


class ZammadTicketMixin(models.AbstractModel):
    """Smart button with the Zammad tickets of a record.

    By default a record's tickets are those linked to it in Zammad (sidebar
    "Odoo" in the ticket). Contacts override _zammad_ticket_params to ask for
    the tickets of the contact instead.
    """

    _name = "zammad.ticket.mixin"
    _description = "Zammad Tickets of a Record"

    zammad_ticket_count = fields.Integer(
        string="Tickets",
        compute="_compute_zammad_ticket_count",
    )

    def _zammad_ticket_params(self):
        self.ensure_one()
        return {"model": self._name, "id": self.id}

    @api.depends_context("uid")
    def _compute_zammad_ticket_count(self):
        tickets = self.env["zammad.ticket"]
        # Only a form view shows the button; lists stay free of HTTP calls.
        if len(self) != 1 or not self.id or not tickets._zammad_configured():
            self.zammad_ticket_count = 0
            return
        self.zammad_ticket_count = len(
            tickets._zammad_fetch(
                self._zammad_ticket_params(), raise_on_error=False, timeout=COUNT_TIMEOUT
            )
        )

    def action_view_zammad_tickets(self):
        self.ensure_one()
        tickets = self.env["zammad.ticket"]
        rows = tickets._zammad_fetch(self._zammad_ticket_params())
        records = tickets.create([tickets._zammad_values(row) for row in rows])
        return {
            "type": "ir.actions.act_window",
            "name": self.env._("Tickets of %(name)s", name=self.display_name),
            "res_model": "zammad.ticket",
            "view_mode": "list",
            "domain": [("id", "in", records.ids)],
            "context": {"create": False, "edit": False, "delete": False},
            "target": "current",
        }
