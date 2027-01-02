import logging
import smtplib
from email.message import EmailMessage

from app.core.config import get_settings

logger = logging.getLogger("tenaye.email")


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

    sender = settings.smtp_from_email or settings.smtp_username
    message = EmailMessage()
    message["Subject"] = "Tenaye password reset code"
    message["From"] = sender
    message["To"] = recipient_email
    message.set_content(
        "Your Tenaye password reset code is:\n\n"
        f"{code}\n\n"
        f"This code expires in {settings.password_reset_expire_minutes} minutes.\n"
        "If you did not request a password reset, you can ignore this email."
    )

    _send_smtp_message(message, "Password reset", recipient_email, code)


def _send_smtp_message(
    message: EmailMessage, label: str, recipient_email: str, code: str
) -> None:
    settings = get_settings()
    try:
        if settings.smtp_port == 465:
            with smtplib.SMTP_SSL(
                settings.smtp_host, settings.smtp_port, timeout=15
            ) as server:
                server.login(
                    settings.smtp_username or "",
                    settings.smtp_password.get_secret_value()
                    if settings.smtp_password
                    else "",
                )
                server.send_message(message)
        else:
            with smtplib.SMTP(
                settings.smtp_host, settings.smtp_port, timeout=15
            ) as server:
                server.starttls()
                server.login(
                    settings.smtp_username or "",
                    settings.smtp_password.get_secret_value()
                    if settings.smtp_password
                    else "",
                )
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

    sender = settings.smtp_from_email or settings.smtp_username
    message = EmailMessage()
    message["Subject"] = "Tenaye email verification code"
    message["From"] = sender
    message["To"] = recipient_email
    message.set_content(
        "Welcome to Tenaye! Your email verification code is:\n\n"
        f"{code}\n\n"
        f"This code expires in {settings.password_reset_expire_minutes} minutes.\n"
        "If you did not create a Tenaye account, you can ignore this email."
    )
    _send_smtp_message(message, "Password reset", recipient_email, code)


def _send_smtp_message(
    message: EmailMessage, label: str, recipient_email: str, code: str
) -> None:
    settings = get_settings()
    try:
        if settings.smtp_port == 465:
            with smtplib.SMTP_SSL(
                settings.smtp_host, settings.smtp_port, timeout=15
            ) as server:
                server.login(
                    settings.smtp_username or "",
                    settings.smtp_password.get_secret_value()
                    if settings.smtp_password
                    else "",
                )
                server.send_message(message)
        else:
            with smtplib.SMTP(
                settings.smtp_host, settings.smtp_port, timeout=15
            ) as server:
                server.starttls()
                server.login(
                    settings.smtp_username or "",
                    settings.smtp_password.get_secret_value()
                    if settings.smtp_password
                    else "",
                )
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
