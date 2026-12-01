"""Limites des médias et du profil. Les mêmes que dans l'application (`media_rules.dart`) :
l'application contrôle d'abord pour éviter un envoi inutile, mais le serveur ne lui fait jamais
confiance."""

MB = 1024 * 1024

MAX_VIDEOS = 5
MAX_PHOTOS = 5
MAX_DOCUMENTS = 2

MAX_VIDEO_BYTES = 20 * MB
MAX_PHOTO_BYTES = 10 * MB
MAX_DOCUMENT_BYTES = 10 * MB
MAX_VIDEO_SECONDS = 20

VIDEO_EXTENSIONS = {"mp4", "m4v", "mov"}
PHOTO_EXTENSIONS = {"jpg", "jpeg", "png", "gif"}
DOCUMENT_EXTENSIONS = {"jpg", "jpeg", "png"}

DOC_TYPES = {"student_card", "registration_form", "course_sheet", "other"}

MIN_AGE = 18
MAX_AGE = 99
MIN_BIO = 10
MAX_BIO = 500

# Délai laissé pour vérifier un compte quand la vérification est reportée.
VERIFICATION_DEADLINE_DAYS = 7
