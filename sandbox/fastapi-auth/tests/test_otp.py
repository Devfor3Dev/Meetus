import pytest

from app.config import Settings
from tests.conftest import (
    EMAIL,
    PASSWORD,
    RecordingSender,
    error_code,
    login_start,
    register,
    verified_account,
    verify_code,
)


def _wrong(code: str) -> str:
    return "000000" if code != "000000" else "111111"


def test_a_wrong_code_is_refused_and_the_right_one_still_works(
    client, sender: RecordingSender
) -> None:
    register(client)
    good = sender.last_code()

    bad = verify_code(client, code=_wrong(good))

    assert bad.status_code == 400
    assert error_code(bad) == "invalid_otp"
    assert verify_code(client, code=good).status_code == 200


def test_a_code_works_only_once(client, sender: RecordingSender) -> None:
    register(client)
    code = sender.last_code()
    verify_code(client, code=code)

    again = verify_code(client, code=code)

    assert again.status_code == 400
    assert error_code(again) == "invalid_otp"


def test_five_wrong_codes_burn_the_code_even_for_the_right_one(
    client, sender: RecordingSender
) -> None:
    register(client)
    good = sender.last_code()
    for _ in range(5):
        verify_code(client, code=_wrong(good))

    refused = verify_code(client, code=good)

    assert refused.status_code == 429
    assert error_code(refused) == "too_many_otp_attempts"


def test_an_expired_code_is_refused(make_client, settings: Settings, sender) -> None:
    client = make_client(settings.model_copy(update={"otp_ttl_seconds": -1}))
    register(client)

    refused = verify_code(client)

    assert refused.status_code == 400
    assert error_code(refused) == "otp_expired"


@pytest.mark.parametrize("code", ["12345", "1234567", "abcdef", "12 456", ""])
def test_a_malformed_code_is_a_validation_error(client, code: str) -> None:
    response = client.post("/auth/otp/verify", json={"email": EMAIL, "code": code})
    assert response.status_code == 422


def test_an_unknown_email_gets_the_same_answer_as_a_wrong_code(client) -> None:
    response = verify_code(client, email="personne@exemple.tg", code="123456")
    assert response.status_code == 400
    assert error_code(response) == "invalid_otp"


def test_a_code_is_bound_to_its_account(client, sender: RecordingSender) -> None:
    register(client, "awa@exemple.tg")
    awa_code = sender.last_code()
    register(client, "kofi@exemple.tg", first_name="Kofi")

    if awa_code == sender.last_code():
        pytest.skip("les deux codes sont identiques par hasard (une chance sur un million)")

    # Le code d'Awa ne confirme pas le compte de Kofi.
    refused = verify_code(client, "kofi@exemple.tg", awa_code)

    assert refused.status_code == 400


def test_resend_sends_a_new_code_but_not_twice_in_a_row(client, sender: RecordingSender) -> None:
    register(client)

    first = client.post("/auth/otp/resend", json={"email": EMAIL})
    second = client.post("/auth/otp/resend", json={"email": EMAIL})

    assert first.status_code == second.status_code == 202
    # Le code de l'inscription vient de partir : le délai empêche d'en renvoyer un autre.
    assert len(sender.sent) == 1


def test_resend_after_the_cooldown_replaces_the_old_code(
    make_client, settings: Settings, sender: RecordingSender
) -> None:
    client = make_client(settings.model_copy(update={"resend_cooldown_seconds": 0}))
    register(client)
    old = sender.last_code()

    client.post("/auth/otp/resend", json={"email": EMAIL})
    new = sender.last_code()
    if old == new:
        pytest.skip("les deux codes sont identiques par hasard (une chance sur un million)")

    assert len(sender.sent) == 2
    assert error_code(verify_code(client, code=old)) == "invalid_otp"
    assert verify_code(client, code=new).status_code == 200


def test_resend_reveals_nothing_about_unknown_accounts(client, sender: RecordingSender) -> None:
    unknown = client.post("/auth/otp/resend", json={"email": "personne@exemple.tg"})

    assert unknown.status_code == 202
    assert unknown.json() == {"status": "otp_sent"}
    assert sender.sent == []


def test_resend_does_not_let_a_verified_account_skip_its_password(
    client, sender: RecordingSender
) -> None:
    verified_account(client, sender)
    sender.sent.clear()

    # Sans mot de passe accepté, aucun code de connexion ne part : le code seul ne doit
    # jamais suffire à ouvrir une session.
    client.post("/auth/otp/resend", json={"email": EMAIL})

    assert sender.sent == []


def test_resend_works_during_a_login_in_progress(
    make_client, settings: Settings, sender: RecordingSender
) -> None:
    client = make_client(settings.model_copy(update={"resend_cooldown_seconds": 0}))
    verified_account(client, sender)
    login_start(client)
    sender.sent.clear()

    client.post("/auth/otp/resend", json={"email": EMAIL})

    assert len(sender.sent) == 1
    assert verify_code(client).status_code == 200


def test_the_login_code_is_not_accepted_without_the_password_step(
    client, sender: RecordingSender
) -> None:
    verified_account(client, sender)
    sender.sent.clear()

    # Personne n'a fait l'étape du mot de passe : aucun code n'existe pour ce compte.
    refused = verify_code(client, code="123456")

    assert refused.status_code == 400
    assert error_code(refused) == "invalid_otp"


def test_codes_are_stored_as_hashes_not_in_clear(client, sender: RecordingSender) -> None:
    from sqlalchemy.orm import Session

    from app.auth.models import EmailOtp

    register(client)
    code = sender.last_code()

    with Session(client.app.state.engine) as db:
        record = db.query(EmailOtp).one()
        assert code not in record.code_hash
        assert len(record.code_hash) == 64


def test_a_wrong_password_sends_no_code(client, sender: RecordingSender) -> None:
    verified_account(client, sender)
    sender.sent.clear()

    login_start(client, password=PASSWORD + "x")

    assert sender.sent == []
