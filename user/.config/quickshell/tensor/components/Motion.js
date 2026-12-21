.pragma library
// Tensor motion foundation: quick feedback, readable data, no ambient loops.
// Avoid animating sampled metrics; animate affordances and focus only.
var quick = 140;
var standard = 190;
var deliberate = 260;
var easing = 0.24;
// Notification lifecycle: defer entry, then allow the exit fade to finish.
var mapDelay = 16;
var exitGuard = 20;
