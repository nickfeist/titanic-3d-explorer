"""The woman on a body from our own scripts (method B), for the comparison only."""
import own_body
import woman as dressed


def make():
    return dressed.make(own_body.load(lady=True))
