# Current upstream generic lifetime limitation

V 0.5.3 a941386 accepts the intentionally invalid `borrow_escape.v.txt` probe,
which returns a reference to a local generic owner payload despite explicit
lifetimes. The probe is not executed or counted as an ownership rejection.
An optional generic borrowed-parameter variant also compiled. The production
`override_as_option` API avoids this compiler gap by returning an owned snapshot;
it no longer exports a generic borrowed element reference. See the adapter guide.
