# Copyright 2026 Baumgärtner Marketing GmbH
# License AGPL-3.0 or later (https://www.gnu.org/licenses/agpl).

from odoo import fields, models


class ResConfigSettings(models.TransientModel):
    _inherit = "res.config.settings"

    zammad_url = fields.Char(
        string="Zammad URL",
        config_parameter="zammad_tickets.url",
        help="Address of the Zammad helpdesk, e.g. https://support.example.com",
    )
    zammad_token = fields.Char(
        string="Zammad API Token",
        config_parameter="zammad_tickets.token",
        help="Access token of a Zammad agent (Profile → Token Access, "
        "permission ticket.agent). Odoo shows the tickets this agent may see.",
    )
