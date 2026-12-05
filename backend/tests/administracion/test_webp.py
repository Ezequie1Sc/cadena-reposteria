from io import BytesIO

import pytest
from fastapi import HTTPException
from PIL import Image

from app.core.config import settings
from app.modules.administracion.images import validate_image


def encoded(image, fmt, **options):
    stream = BytesIO()
    image.save(stream, fmt, **options)
    return stream.getvalue()


def test_orientation_resize_and_strip_metadata():
    exif = Image.Exif()
    exif[274] = 6
    data = encoded(Image.new("RGB", (2000, 500)), "JPEG", exif=exif)
    output, ext, mime = validate_image(data, "image/jpeg")
    with Image.open(BytesIO(output)) as result:
        assert (result.format, ext, mime) == ("WEBP", "webp", "image/webp")
        assert result.size == (480, 1920)
        assert not result.getexif()


def test_transparency_and_small_image():
    data = encoded(Image.new("RGBA", (3, 5), (20, 40, 80, 73)), "PNG")
    result = Image.open(BytesIO(validate_image(data, "image/png")[0]))
    assert result.size == (3, 5)
    assert result.getpixel((1, 1))[3] == 73


def test_invalid_and_oversized_images(monkeypatch):
    for data in (b"", b"abc", encoded(Image.new("RGB", (16385, 1)), "PNG")):
        with pytest.raises(HTTPException):
            validate_image(data, "image/png")
    monkeypatch.setattr(settings, "image_output_max_bytes", 1)
    with pytest.raises(HTTPException) as exc:
        validate_image(encoded(Image.new("RGB", (3, 3)), "PNG"), "image/png")
    assert exc.value.status_code == 413


def test_animation_unsupported_and_pixel_limit(monkeypatch):
    frame = Image.new("RGB", (50, 50), "white")
    animated = encoded(frame, "PNG", save_all=True, append_images=[Image.new("RGB", frame.size)])
    for data, mime in ((animated, "image/png"), (encoded(frame, "GIF"), "image/gif")):
        with pytest.raises(HTTPException):
            validate_image(data, mime)
    monkeypatch.setattr(Image, "MAX_IMAGE_PIXELS", 1500)
    with pytest.raises(HTTPException) as err:
        validate_image(encoded(frame, "PNG"), "image/png")
    assert err.value.status_code == 422
