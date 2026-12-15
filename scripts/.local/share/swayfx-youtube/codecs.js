// Verified against: https://developer.mozilla.org/en-US/docs/Web/API/MediaSource/isTypeSupported_static
// Reviewed: 2026-12-15
(() => {
    const av1 = /^\s*video\/[^;]+;.*\bcodecs\s*=[^;]*\bav01\b/i;
    const supports = MediaSource.isTypeSupported;
    const canPlay = HTMLMediaElement.prototype.canPlayType;

    MediaSource.isTypeSupported = function (type) {
        return av1.test(type) ? false : supports.apply(this, arguments);
    };
    HTMLMediaElement.prototype.canPlayType = function (type) {
        return av1.test(type) ? "" : canPlay.apply(this, arguments);
    };
})();
