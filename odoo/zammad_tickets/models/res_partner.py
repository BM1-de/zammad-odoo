# Copyright 2026 Baumgärtner Marketing GmbH
# License AGPL-3.0 or later (https://www.gnu.org/licenses/agpl).

from odoo import models


class ResPartner(models.Model):
    _name = "res.partner"
    _inherit = ["res.partner", "zammad.ticket.mixin"]

    def _zammad_ticket_params(self):
        """A person: its own tickets. A company: those of all its contacts."""
        self.ensure_one()
        partners = self | self.child_ids if self.is_company else self
        emails = [email for email in partners.mapped("email") if email]
        return {"partner_ids[]": partners.ids, "emails[]": emails}
