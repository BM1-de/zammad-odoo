# Copyright 2026 Baumgärtner Marketing GmbH
# License AGPL-3.0 or later (https://www.gnu.org/licenses/agpl).

import logging

import requests

from odoo import api, fields, models
from odoo.exceptions import UserError

_logger = logging.getLogger(__name__)

TIMEOUT = 8
# A form view waits for the ticket count, so it gives up sooner than a list.
COUNT_TIMEOUT = 3


class ZammadTicket(models.TransientModel):
    """A Zammad ticket as read from Zammad a moment ago.

    Tickets live in Zammad; Odoo only shows them. The rows are filled each
    time a ticket list is opened and cleaned up by Odoo's transient vacuum.
    """

    _name = "zammad.ticket"
    _description = "Zammad Ticket"
    _order = "updated_at desc"
    _rec_name = "title"

    zammad_id = fields.Integer(string="Zammad ID", readonly=True)
    number = fields.Char(readonly=True)
    title = fields.Char(readonly=True)
    state = fields.Char(readonly=True)
    priority = fields.Char(readonly=True)
    customer = fields.Char(readonly=True)
    owner = fields.Char(readonly=True)
    created_at = fields.Datetime(string="Created", readonly=True)
    updated_at = fields.Datetime(string="Updated", readonly=True)
    url = fields.Char(string="Link", readonly=True)

    @api.model
    def _zammad_config(self):
        params = self.env["ir.config_parameter"].sudo()
        url = (params.get_param("zammad_tickets.url") or "").strip().rstrip("/")
        token = (params.get_param("zammad_tickets.token") or "").strip()
        return url, token

    @api.model
    def _zammad_configured(self):
        url, token = self._zammad_config()
        return bool(url and token)

    @api.model
    def _zammad_fetch(self, params, raise_on_error=True, timeout=TIMEOUT):
        """Ask the Zammad integration for tickets; returns a list of dicts."""
        url, token = self._zammad_config()
        if not url or not token:
            if raise_on_error:
                raise UserError(
                    self.env._(
                        "Zammad is not configured yet: enter its URL and an API "
                        "token in Settings → General Settings → Integrations."
                    )
                )
            return []

        try:
            response = requests.get(
                f"{url}/api/v1/integration/odoo/tickets",
                params=params,
                headers={
                    "Authorization": f"Token token={token}",
                    "Accept": "application/json",
                },
                timeout=timeout,
            )
            response.raise_for_status()
            return response.json().get("tickets", [])
        except (requests.RequestException, ValueError) as error:
            _logger.warning("Zammad tickets could not be read: %s", error)
            if raise_on_error:
                raise UserError(
                    self.env._("Zammad could not be reached: %(error)s", error=error)
                ) from error
            return []

    @api.model
    def _zammad_values(self, ticket):
        return {
            "zammad_id": ticket.get("id"),
            "number": ticket.get("number"),
            "title": ticket.get("title"),
            "state": ticket.get("state"),
            "priority": ticket.get("priority"),
            "customer": ticket.get("customer"),
            "owner": ticket.get("owner"),
            "created_at": self._zammad_datetime(ticket.get("created_at")),
            "updated_at": self._zammad_datetime(ticket.get("updated_at")),
            "url": ticket.get("url"),
        }

    @api.model
    def _zammad_datetime(self, value):
        if not value:
            return False
        # Zammad sends ISO 8601 in UTC, e.g. 2026-11-30T12:01:59.753Z
        return fields.Datetime.to_datetime(value[:19].replace("T", " "))

    def action_open_in_zammad(self):
        self.ensure_one()
        return {"type": "ir.actions.act_url", "url": self.url, "target": "new"}
