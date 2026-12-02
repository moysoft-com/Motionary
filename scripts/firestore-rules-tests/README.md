# Firestore security-rule tests

Install the dependencies with `npm install` in this directory. With the Firebase
CLI and Java installed, start the Firestore emulator for a demo project from the
repository root, then run:

```sh
FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 npm test --prefix scripts/firestore-rules-tests
```

The tests load `firestore.rules` into the emulator and clear its data. Run them
only against a disposable emulator, never a production database. They cover normal
feedback flows, voting integrity, the cooldown, and legacy vote removal.
