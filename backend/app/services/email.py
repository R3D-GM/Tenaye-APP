import logging
import smtplib
import ssl
from email.message import EmailMessage

from app.core.config import get_settings

logger = logging.getLogger("tenaye.email")


def _send_email(recipient_email: str, subject: str, body: str, dev_label: str) -> None:
    settings = get_settings()
    if not settings.smtp_username or settings.smtp_password is None:
        logger.warning(
            "SMTP is not configured. %s for %s is logged for development only.",
            dev_label,
            recipient_email,
        )
        print(f"[DEV] {dev_label} for {recipient_email}: see email body")
        return

    sender = settings.smtp_from_email or settings.smtp_username
    message = EmailMessage()
    message["Subject"] = subject
    message["From"] = sender
    message["To"] = recipient_email
    message.set_content(body)

    password = settings.smtp_password.get_secret_value()
    context = ssl.create_default_context()

    if settings.smtp_port == 465:
        with smtplib.SMTP_SSL(
            settings.smtp_host,
            settings.smtp_port,
            timeout=15,
            context=context,
        ) as server:
            server.login(settings.smtp_username, password)
            server.send_message(message)
        return

    with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=15) as server:
        server.ehlo()
        server.starttls(context=context)
        server.ehlo()
        server.login(settings.smtp_username, password)
        server.send_message(message)


def send_password_reset_email(recipient_email: str, code: str) -> None:
    settings = get_settings()
    if not settings.smtp_username or settings.smtp_password is None:
        logger.warning(
            "SMTP is not configured. Password reset code for %s: %s",
            recipient_email,
            code,
        )
        print(f"[DEV] Password reset code for {recipient_email}: {code}")
        return

    _send_email(
        recipient_email=recipient_email,
        subject="Tenaye password reset code",
        body=(
            "Your Tenaye password reset code is:\n\n"
            f"{code}\n\n"
            f"This code expires in {settings.password_reset_expire_minutes} minutes.\n"
            "If you did not request a password reset, you can ignore this email."
        ),
        dev_label="Password reset code",
    )


def send_verification_email(recipient_email: str, code: str) -> None:
    settings = get_settings()
    if not settings.smtp_username or settings.smtp_password is None:
        logger.warning(
            "SMTP is not configured. Email verification code for %s: %s",
            recipient_email,
            code,
        )
        print(f"[DEV] Email verification code for {recipient_email}: {code}")
        return

    _send_email(
        recipient_email=recipient_email,
        subject="Tenaye email verification code",
        body=(
            "Welcome to Tenaye! Your email verification code is:\n\n"
            f"{code}\n\n"
            f"This code expires in {settings.password_reset_expire_minutes} minutes.\n"
            "If you did not create a Tenaye account, you can ignore this email."
        ),
        dev_label="Email verification code",
    )
