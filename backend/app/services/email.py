import logging
import smtplib
import ssl
from email.message import EmailMessage

from app.core.config import get_settings

logger = logging.getLogger("tenaye.email")


def _send_email(
    recipient_email: str,
    subject: str,
    body: str,
    label: str,
    code: str,
) -> None:
    settings = get_settings()
    if not settings.smtp_username or settings.smtp_password is None:
        logger.warning(
            "SMTP is not configured. %s code for %s: %s",
            label,
            recipient_email,
            code,
        )
        print(f"[DEV] {label} code for {recipient_email}: {code}")
        return

    sender = settings.smtp_from_email or settings.smtp_username
    message = EmailMessage()
    message["Subject"] = subject
    message["From"] = sender
    message["To"] = recipient_email
    message.set_content(body)

    password = settings.smtp_password.get_secret_value()
    context = ssl.create_default_context()

    try:
        if settings.smtp_port == 465:
            with smtplib.SMTP_SSL(
                settings.smtp_host,
                settings.smtp_port,
                timeout=15,
                context=context,
            ) as server:
                server.login(settings.smtp_username, password)
                server.send_message(message)
        else:
            with smtplib.SMTP(
                settings.smtp_host,
                settings.smtp_port,
                timeout=15,
            ) as server:
                server.ehlo()
                server.starttls(context=context)
                server.ehlo()
                server.login(settings.smtp_username, password)
                server.send_message(message)
    except (smtplib.SMTPException, OSError) as exc:
        logger.warning(
            "Failed to send %s email to %s (%s). Code: %s",
            label.lower(),
            recipient_email,
            exc,
            code,
        )
        print(f"[DEV] {label} code for {recipient_email}: {code}")


def send_password_reset_email(recipient_email: str, code: str) -> None:
    settings = get_settings()
    _send_email(
        recipient_email=recipient_email,
        subject="Tenaye password reset code",
        body=(
            "Your Tenaye password reset code is:\n\n"
            f"{code}\n\n"
            f"This code expires in {settings.password_reset_expire_minutes} minutes.\n"
            "If you did not request a password reset, you can ignore this email."
        ),
        label="Password reset",
        code=code,
    )


def send_verification_email(recipient_email: str, code: str) -> None:
    settings = get_settings()
    _send_email(
        recipient_email=recipient_email,
        subject="Tenaye email verification code",
        body=(
            "Welcome to Tenaye! Your email verification code is:\n\n"
            f"{code}\n\n"
            f"This code expires in {settings.password_reset_expire_minutes} minutes.\n"
            "If you did not create a Tenaye account, you can ignore this email."
        ),
        label="Email verification",
        code=code,
    )