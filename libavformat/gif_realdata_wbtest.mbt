///|
/// GIF against FFmpeg 9.0.3. The references are in scratch/gif_ref/gen.sh:
/// palette (pal8) pictures of testsrc2 written as PNG frames and, by FFmpeg's
/// GIF encoder from the same frames, as four files: the default settings
/// (offsetting and transparency for unchanged pixels), both optimizations
/// off, a palette per picture (so later ones carry a local palette), and a
/// picture with real transparency. The rows are FFmpeg's `ffprobe` packet
/// times (hundredths of a second) and `-f framemd5 -pix_fmt bgra` checksums.

let gif_ref_anim_gif_b64 = b"R0lGODlhQAAwAPf/MQAAPwAA/wA/AAA/PwD/AAD//x8APz8AAD8APz8/AIAA//8AAP8A//+AAP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AAD/ACH/C05FVFNDQVBFMi4wAwEAAAAh+QQEFAAfACwAAAAAQAAwAAAI/wAVCBwocIFBAggTKnTAsKFDBwEiSpwYgIHFixgLaNzIsQBBggYXKBxJ4KFJiigxqmTQsaVAAzBjHpgpoKbNmwly6tyZAIDPn0ABIBhKtOiAo0iTDngZE+bMAzejCuBJNajVolgRKN3KtOlTqTip7rQaNKvRrUm7yqQJtqbYsWR/miWKNq2Cpg3yNoBaU28Dm28T+AU6eO7QAX6T5u2a18CBvH3/CoA8VWzennl9ZgaQ1zCCvEdBI24wwODMvE8f670JOedl1w1yatZLuAHRzkNFh9Z71LTq1H5Z/4Wt8/XszbNv285NGmni0gtO70UdHHJrqpczD9a+PCvo77wb+P+mPn219eHYY3Pnzrk7VvCjv4/f+zS4zes8jbdH3n6u7vjNzQfcaveh95pgsfW0XwO1KaecYrxBVx99lFUoGXHFxdbebMk5+OBou0k4IWoFUlaZZbT9VJhhAELoW2pftXXiW3HJxWJdvUUHY4xtBSZbjULdiOOLO8o4o1hABjkXjjnuyCNYPipYo2dMiuikkVEmSSWTRMKIpY9aCllXl6l9GViYS3Kp45UyZgnklkOuWWSbYL4pJlpkPimVm1PeuVWebPVYZ59pxulkoFAOGhecY8rpJZ1n2lloo4fyJWikhJpVJaCWJorpon4qxamZNEqqqZqVkoqkqVlt6miZkJaXmmmrqB6qalWsYuVqqrGuOquutbJ5qaygTornq3pGxWexp8YZ0rMHkZSQSQ+hRNFKGbXEEbTcSjsttQ1ZOxG2F2m7LbfPeosQuOGKGxG5Fpm7EbrpqssuQ+6+C6+8GtEbkrol3ZtvRfvy62+03t4LUb7wsmTwwQArPHDD/BZwsEj2CsxwwfJeHLHG7lL8sL8fszsxx+YGBAAh+QQFFAD/ACwAAAAACwALAAAIMgAXCBwo8J9BggQN/hN4oKFDhQwVGjRAMaJEigYsKsSo8WLHfwYkgpyI8SJJiiZHjgwIACH5BAUUAP8ALAMAAwAKAAsAAAguAA8IHCjw3z+CBA0iHKjwgMGH/wwYKAgx4sSKEB1iVLixogGDHz1KDAlxJMmAAAA7"

let gif_ref_plain_gif_b64 = b"R0lGODlhQAAwAPf/MQAAPwAA/wA/AAA/PwD/AAD//x8APz8AAD8APz8/AIAA//8AAP8A//+AAP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AAD/ACH/C05FVFNDQVBFMi4wAwEAAAAh+QQEFAAfACwAAAAAQAAwAAAI/wAVCBwocIFBAggTKnTAsKFDBwEiSpwYgIHFixgLaNzIsQBBggYXKBxJ4KFJiigxqmTQsaVAAzBjHpgpoKbNmwly6tyZAIDPn0ABIBhKtOiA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"

let gif_ref_local_gif_b64 = b"R0lGODlhQAAwAPf/MQAA/wA/PgD/AQEAPwE/AQH//x8APz4APj5AAD8AAIAA//4AAP8A/v+AAP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AP//AAD/ACH/C05FVFNDQVBFMi4wAwEAAAAh+QQEFAAfACwAAAAAQAAwAAAI/wAVCBwocIFBAQgTKnTAsKFDBwAiSpwIgIHFixgLaNzIsQBBggYXKBwp4KFJiigxqmTQsaVAAzBjJphJoKbNmwhy6tyJYIDPn0AHHBhKtGiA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"

let gif_ref_alpha_gif_b64 = b"R0lGODlhQAAwAPf/MQAA//8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAP8AAAD/ACH/C05FVFNDQVBFMi4wAwEAAAAh+QQJFAD/ACw/AC8AAQABAAAIBAD/BQQAIfkECRQA/wAsPwAvAAEAAQAACAQA/wUEADs="

let gif_ref_alpha_01_png_b64 = b"iVBORw0KGgoAAAANSUhEUgAAAEAAAAAwCAMAAACWlYwtAAAACXBIWXMAAAABAAAAAQBPJcTWAAADAFBMVEUAAP//AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAAA/wBoSnvmAAABAHRSTlP///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////8AU/cHJQAAACpJREFUeJztzLENAAAIwzCQ+P9lOKILg7PHvZU14Q8AAAAAAAAAAADeAge1wQG9MMJ3UQAAAABJRU5ErkJggg=="

let gif_ref_alpha_02_png_b64 = b"iVBORw0KGgoAAAANSUhEUgAAAEAAAAAwCAMAAACWlYwtAAAACXBIWXMAAAABAAAAAQBPJcTWAAADAFBMVEUAAP//AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAD/AAAA/wBoSnvmAAABAHRSTlP///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////8AU/cHJQAAACpJREFUeJztzLENAAAIwzCQ+P9lOKILg7PHvZU14Q8AAAAAAAAAAADeAge1wQG9MMJ3UQAAAABJRU5ErkJggg=="

let gif_ref_default_01_png_b64 = b"iVBORw0KGgoAAAANSUhEUgAAAEAAAAAwCAMAAACWlYwtAAAACXBIWXMAAAABAAAAAQBPJcTWAAADAFBMVEUAAD8AAP8APwAAPz8A/wAA//8fAD8/AAA/AD8/PwCAAP//AAD/AP//gAD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wAA/wAfn6ZpAAABAHRSTlP///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////8AU/cHJQAAARlJREFUeJztU+1uwyAMNBKwCuT3f1AEaQndZsxnq7aTtvyoJiwltgg+zndEGCghAC7QwvQK3Chtr8ZOkPDHIIDUGHz21X1s+Bpl6tXYeQiD9wD4oCdCEdrffEb2AeHGD7YpcJa1/yK03qnfg7V+6k8bomMUxH3qD2BMyFkK0l9DFBC15dM9I8isOb8cIp/uUBGCAn7R6cGYzOIwETVLADxEjua5xDI6VgnaGIYloHwYg1izv/uetpLd3Xpo+RkDOV3cOdR8zTuDqHUkFYqFdrBIUqZqYbayt+6qWJitLAwIgacgC+sUqSFgsTBbeYImYrUwZ/mDBLC9luB9fqYFsAAWwAL4JwAd49pX1dhwfnTY9dHi7xksgAUA3/DlXq0ID6O/AAAAAElFTkSuQmCC"

let gif_ref_default_02_png_b64 = b"iVBORw0KGgoAAAANSUhEUgAAAEAAAAAwCAMAAACWlYwtAAAACXBIWXMAAAABAAAAAQBPJcTWAAADAFBMVEUAAD8AAP8APwAAPz8A/wAA//8fAD8/AAA/AD8/PwCAAP//AAD/AP//gAD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wAA/wAfn6ZpAAABAHRSTlP///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////8AU/cHJQAAARlJREFUeJztU+2qwyAMzSDWoeT9H1S0a+t2r8bPjW4X1v24DKWYEJNjco49aahrqZ5qQdNcvZMJCAdXAPDFv9Xo1hJ+mlsTu0zuoMt5q4Nj61MAEhK1kWh7d0ysA8GdHiyTY4u5fgEpfai3oLXt6v1MZBiFaOvqHSjlosVSD4vUfLtlBIyc82aI+HZDIiAI4C3c7pSKXXyMRJlfl84UFM2R0uiUKShjKKYg2AhwKt+RDtZs7cO5n5M1D3FX7DMOsHu4/RL9M68drNO0wpQl1K0Lj+izhFHKWrqJJGGUMnUQEHiKIGGewhcEShJGKc9QSMwSRot/UADzawr+z880AAbAABgAXwJQMa41KlrCZe+y617w/Q4GwACAX0tfX6we1T/4AAAAAElFTkSuQmCC"

let gif_ref_default_03_png_b64 = b"iVBORw0KGgoAAAANSUhEUgAAAEAAAAAwCAMAAACWlYwtAAAACXBIWXMAAAABAAAAAQBPJcTWAAADAFBMVEUAAD8AAP8APwAAPz8A/wAA//8fAD8/AAA/AD8/PwCAAP//AAD/AP//gAD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wAA/wAfn6ZpAAABAHRSTlP///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////8AU/cHJQAAARhJREFUeJztk12vwiAMhnsSGAbS//9DCcxtqKeUT830QndhDFxQ0pWX8j7sz0AdS13plrRtaXYqQcCHgwRCWV9rdmsFt7ashV3lIR18hcBN0bQICNFod/cZmQPCHQ/G5DkmAUVglFoIlANjXLc/zIiWVRC3br8HrX2MLDBFsItSfLpjBRE958ki8ukWJSlI4IlO91rHLg4zUeXXZbIFhbnAdHXMFpRraLaA4mEdlNftHr6HOUX7kPclPutAdA+3H7J/5rWDdVIroUgITesiCBEywoiybt1kQhhRpg7WaaKJEeZbhKKACWFEeYJiYkYYY77C+swCmF9b8DU/0xAYAkNgCPyKQNW41KxsBee9wy57yfc7GAJDAP4BtW5gocto6tUAAAAASUVORK5CYII="

let gif_ref_local_01_png_b64 = b"iVBORw0KGgoAAAANSUhEUgAAAEAAAAAwCAMAAACWlYwtAAAACXBIWXMAAAABAAAAAQBPJcTWAAADAFBMVEUAAP8APz4A/wEBAD8BPwEB//8fAD8+AD4+QAA/AACAAP/+AAD/AP7/gAD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wAA/wB3U0JWAAABAHRSTlP///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////8AU/cHJQAAAR1JREFUeJztVstuxCAMdBpDBeL/P7RC0A2oqg3moW1Xe9gc0gqixJZjD/YMkbJZqGsDiNCW6x58wC/R2wgivLgIIBdnB3jr0WMk7MNN3cvndnANgHeogxmYxQBQdAWyrFWY4iyILxal/rYjJqqPYEyc6lOyNlA93faY6j0459niRjwj5B0ymrJ7LAiKOS+PYG3ZPVhNCBrKg3b3znEXp5GIoq0RCprmStXRrVDQxnCFArKnddDOVrx7n6SVcBf3zT7qQE0Hd156Pua9g4yYyasSmtFFUiqJhCxlLz10lZClrB0QQpmCJJQpUkNQVUKWknMriEjIFp9QIEgPKbjOx7QAFsACWAD/BKD/Gn31qB4Jn8M18DPzGiMsgL8P8A2jrlytc9KPOgAAAABJRU5ErkJggg=="

let gif_ref_local_02_png_b64 = b"iVBORw0KGgoAAAANSUhEUgAAAEAAAAAwCAMAAACWlYwtAAAACXBIWXMAAAABAAAAAQBPJcTWAAADAFBMVEUAAP8APz4A/wEBAD8BPwEB//8fAD8+AD4+QAA/AACAAP/+AAD/AP7/gAD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wAA/wB3U0JWAAABAHRSTlP///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////8AU/cHJQAAASBJREFUeJztVttuwyAMdVcIgvL/HzohWEI2zQZjWC/aQ/rQTTgBWw4+2D5EyekCIkks353vcMe7dqeCg4IAX81+E+/WF5y7mcXaf2bweTCDY/IsAAO1tRZGMgA0XhG1wxEHPxESilYcv4IxCeNx2DTE5+xcxHgcbhviA3gfSKsWD6uxZfdUEDT1vEzRubJ7dAsiLFAm3D14T1k8rYmGT5flFjTOta6lO25BK8OXFqAmgHO7j2TQzla6ep45lXjlD00/6oEeDu4oy3jMJYNdqR2tSqHtWWStM1NIVErotlQKicqaASKUKpBCriI3BF0pJCppbQVhCkmrX1rASA9b8Dov0wSYABNgAvwTAPk1kp8l/HyIfHTTwu3K1yhhAvx9gG/Crl2nnQ6kNwAAAABJRU5ErkJggg=="

let gif_ref_local_03_png_b64 = b"iVBORw0KGgoAAAANSUhEUgAAAEAAAAAwCAMAAACWlYwtAAAACXBIWXMAAAABAAAAAQBPJcTWAAADAFBMVEUAAP8APz4A/wEBAD8BPwEB//8fAD8+AD4+QAA/AACAAP/+AAD/AP7/gAD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wD//wAA/wB3U0JWAAABAHRSTlP///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////8AU/cHJQAAASBJREFUeJztVsuOwyAM9LYQBMv/f2iFSBOyVW0wBvVxag7pCqpgy8HD2ANqfn5Bxiyeb8ELvIguLajgw4EAt+qfJLq2BefmJvG2fRkcAuDP4LSc4GahFwNA4y+idfjELk6ChGwLgEFhjFnAYra1c5efknMR8/Fxa5cfwPtAVhUaKOxiTN59zgiaep6n6FzePboJESbIE+4evCcWuzXR8Omy3IKqudaldMctqGX43AK0uzGop3t+eJ+YSnyIh2rfMdDdwe3H1B9zYbAps6FXJLSNRdI6sYQkpaSuU5GQpCwMNqXyDUEJuYpUEXSRkKSktQWEJSTLJdTr9dQCRnrbgsNcpgEwAAbAAPgvAPJpJB9L+Pch49pcC88rj1HCAPh+gDso316bmAfxMgAAAABJRU5ErkJggg=="


let gif_ref_anim_gif_pts : Array[Int64] = [0L, 20L, 40L]
let gif_ref_anim_gif_md5 : Array[String] = ["a537268b2a92c9971c0741b23501b0c5", "6886c2e4889a5d7a079999d43047562c", "2d115816a7bfda38781da648228ccf27"]

let gif_ref_plain_gif_pts : Array[Int64] = [0L, 20L, 40L]
let gif_ref_plain_gif_md5 : Array[String] = ["a537268b2a92c9971c0741b23501b0c5", "6886c2e4889a5d7a079999d43047562c", "2d115816a7bfda38781da648228ccf27"]

let gif_ref_local_gif_pts : Array[Int64] = [0L, 20L, 40L]
let gif_ref_local_gif_md5 : Array[String] = ["febc32d9d591212800d79d6a0f35f03d", "8967e4f7d2b75373f7224f03eda874c7", "d0eec00474e1361a288a71b75c158ddb"]

let gif_ref_alpha_gif_pts : Array[Int64] = [0L, 20L]
let gif_ref_alpha_gif_md5 : Array[String] = ["4975d00753e9dbbbc55c76edc09357fd", "4975d00753e9dbbbc55c76edc09357fd"]


///|
fn gif_ref(name : String) -> Bytes raise {
  let b64 = match name {
    "anim.gif" => gif_ref_anim_gif_b64
    "plain.gif" => gif_ref_plain_gif_b64
    "local.gif" => gif_ref_local_gif_b64
    "alpha.gif" => gif_ref_alpha_gif_b64
    "alpha_01.png" => gif_ref_alpha_01_png_b64
    "alpha_02.png" => gif_ref_alpha_02_png_b64
    "default_01.png" => gif_ref_default_01_png_b64
    "default_02.png" => gif_ref_default_02_png_b64
    "default_03.png" => gif_ref_default_03_png_b64
    "local_01.png" => gif_ref_local_01_png_b64
    "local_02.png" => gif_ref_local_02_png_b64
    "local_03.png" => gif_ref_local_03_png_b64
    _ => fail("no such reference: \{name}")
  }
  @libavutil.av_base64_decode(b64, 262144).unwrap()
}

///|
fn gif_ref_md5s(name : String) -> Array[String] {
  match name {
    "anim.gif" => gif_ref_anim_gif_md5
    "plain.gif" => gif_ref_plain_gif_md5
    "local.gif" => gif_ref_local_gif_md5
    "alpha.gif" => gif_ref_alpha_gif_md5
    _ => abort("no such reference")
  }
}

///|
fn gif_ref_pts(name : String) -> Array[Int64] {
  match name {
    "anim.gif" => gif_ref_anim_gif_pts
    "plain.gif" => gif_ref_plain_gif_pts
    "local.gif" => gif_ref_local_gif_pts
    "alpha.gif" => gif_ref_alpha_gif_pts
    _ => abort("no such reference")
  }
}

///|
fn gif_md5(data : Bytes) -> String {
  let digest = FixedArray::make(16, b'\x00')
  @libavutil.av_md5_sum(digest, data, data.length())
  let hex = "0123456789abcdef"
  let text = StringBuilder()
  for byte in digest {
    text.write_char(hex.get_char((byte.to_int() >> 4) & 15).unwrap())
    text.write_char(hex.get_char(byte.to_int() & 15).unwrap())
  }
  text.to_string()
}

///|
/// Open a reference file, check its packet times against FFmpeg's, decode
/// the packets and play the file through `MediaFile`; all pictures must be
/// FFmpeg's frames.
fn gif_check_file(name : String, frames : Int, duration : Double?, loops : Bool) -> Unit raise {
  let data = gif_ref(name)
  assert_eq(av_gif_probe(data), probe_score_max)
  let demux = av_gif_open(data).unwrap()
  assert_eq(demux.width, 64)
  assert_eq(demux.height, 48)
  assert_eq(demux.packets().length(), frames)
  assert_eq(demux.pts(), gif_ref_pts(name))
  assert_eq(Some(demux.duration_seconds()), duration)
  assert_eq(demux.duration(), demux.pts()[frames - 1] + demux.delays()[frames - 1].to_int64())
  // FFmpeg's file loops for ever, or not at all when it has no extension
  assert_eq(demux.loop_count(), if loops { -1 } else { 0 })
  let dec = gif_decoder_new()
  let md5 : Array[String] = []
  for packet in demux.packets() {
    md5.push(gif_md5(dec.decode(packet).unwrap()))
  }
  assert_eq(md5, gif_ref_md5s(name))
  assert_eq(dec.width(), 64)
  assert_eq(dec.height(), 48)
  // the same through `MediaFile`
  let mf = MediaFile::open(data)
  assert_eq(mf.format_name, "gif")
  assert_eq(mf.streams.length(), 1)
  assert_eq(mf.streams[0].codec_id, "gif")
  assert_eq(mf.streams[0].width, 64)
  assert_eq(mf.streams[0].height, 48)
  assert_eq(mf.duration_seconds(), duration)
  let vdec = VideoDecoder::open(mf.streams[0])
  let played : Array[String] = []
  while mf.next_packet() is Some(packet) {
    for frame in vdec.decode(packet) {
      assert_eq(frame.width(), 64)
      assert_eq(frame.height(), 48)
      assert_eq(frame.image_pixel_format(), Some("bgra"))
      // the canvas: 64 x 48 pixels of four bytes
      assert_eq(frame.yuv_bytes().length(), 64 * 48 * 4)
      played.push(gif_md5(frame.yuv_bytes()))
    }
  }
  assert_eq(played, gif_ref_md5s(name))
}

///|
/// The 256 ARGB entries of a pal8 PNG frame (the palette is stored as R, G,
/// B, A quadruples; an unused entry has alpha 0, as in FFmpeg's frames).
fn gif_png_palette(image : @libavcodec.PngImage) -> Array[Int] {
  let pal = Array::make(256, 0)
  for i in 0..<256 {
    pal[i] =
      (image.palette[i * 4 + 3].to_int() << 24) |
      (image.palette[i * 4].to_int() << 16) |
      (image.palette[i * 4 + 1].to_int() << 8) |
      image.palette[i * 4 + 2].to_int()
  }
  pal
}

///|
/// Encode PNG frames the way FFmpeg did for a reference file and compare.
/// Every picture is shown for `delay` hundredths of a second, square pixels
/// (aspect byte 49), looping for ever.
fn gif_check_encode(
  name : String,
  pngs : Array[String],
  offsetting : Bool,
  transdiff : Bool,
  delay : Int32,
) -> Unit raise {
  let enc = gif_encoder_new(
    64,
    48,
    offsetting=offsetting,
    transdiff=transdiff,
    aspect=49,
  ).unwrap()
  let mut out = b""
  for png in pngs {
    let image = @libavcodec.av_png_decode(gif_ref(png)).unwrap()
    assert_eq(image.pix_fmt, "pal8")
    out = out + enc.write_frame(image.pixels, gif_png_palette(image), delay).unwrap()
  }
  out = out + gif_trailer()
  assert_eq(out, gif_ref(name))
}

///|
test "gif: FFmpeg's files demux, decode and play to FFmpeg's frames" {
  gif_check_file("anim.gif", 3, Some(0.6), true)
  gif_check_file("plain.gif", 3, Some(0.6), true)
  gif_check_file("local.gif", 3, Some(0.6), true)
  gif_check_file("alpha.gif", 2, Some(0.4), true)
  // every packet but the first starts without the file signature
  let demux = av_gif_open(gif_ref("anim.gif")).unwrap()
  assert_eq(demux.packets()[0][0:6].to_owned(), b"GIF89a")
  assert_false(demux.packets()[1][0:6].to_owned() == b"GIF89a")
}

///|
test "gif: the encoder gives FFmpeg's files from the same frames" {
  gif_check_encode("anim.gif", ["default_01.png", "default_02.png", "default_03.png"], true, true, 20)
  gif_check_encode("plain.gif", ["default_01.png", "default_02.png", "default_03.png"], false, false, 20)
  gif_check_encode("local.gif", ["local_01.png", "local_02.png", "local_03.png"], false, false, 20)
  gif_check_encode("alpha.gif", ["alpha_01.png", "alpha_02.png"], true, true, 20)
}

///|
test "gif: what is refused or cut short" {
  assert_eq(av_gif_probe(b"GIF89a"), 0)
  assert_eq(av_gif_probe(b"GIF89a\x04\x00\x00\x00"), 0)
  assert_eq(av_gif_probe(b"GIF89a\x04\x00\x00\x00\x00\x00"), 0)
  assert_eq(av_gif_probe(b"GIF87a\x04\x00\x00\x03\xf0\x00\x00"), probe_score_max)
  assert_true(av_gif_open(b"GIF89a") is Err(_))
  assert_true(av_gif_open(b"GIF89a\x04\x00\x00\x00\x00\x00") is Err(_))
  // no picture: no packets
  assert_eq(av_gif_open(b"GIF87a\x04\x00\x04\x00\x00\x00\x00\x3b").unwrap().packets().length(), 0)
  // a picture without a palette cannot be decoded
  let dec = gif_decoder_new()
  let bare = av_gif_open(b"GIF89a\x04\x00\x02\x00\x00\x00\x00\x2c\x00\x00\x00\x00\x04\x00\x02\x00\x00\x02\x02\x44\x01\x00\x3b").unwrap()
  assert_eq(bare.packets().length(), 1)
  assert_true(dec.decode(bare.packets()[0]) is Err(_))
  // decoding before the first packet is refused
  assert_true(gif_decoder_new().decode(b"\x2c\x00\x00") is Err(_))
  assert_true(gif_encoder_new(0, 48) is Err(_))
  assert_true(gif_encoder_new(70000, 48) is Err(_))
  let enc = gif_encoder_new(4, 2).unwrap()
  assert_true(enc.write_frame(b"\x00", Array::make(256, 0), 10) is Err(_))
}

///|
test "gif: an encoded stream decodes back to its pictures" {
  // a 16 x 4 picture of two colors that change, with a local palette
  let width = 16
  let height = 4
  let palette = Array::make(256, 0xff000000)
  palette[1] = 0xff3366cc
  palette[7] = 0x80ffffff
  let pixels = Bytes::make(width * height, 1)
  let enc = gif_encoder_new(16, 4, aspect=0, loops=-1).unwrap()
  let first = enc.write_frame(pixels, palette, 7).unwrap()
  // second picture: the left half changes to color 7
  let changed : Array[Byte] = []
  for y in 0..<height {
    for x in 0..<width {
      changed.push(if x < width / 2 { 7 } else { 1 })
    }
  }
  let second_pixels = Bytes::from_array(changed)
  let stream = first + enc.write_frame(second_pixels, palette, 9).unwrap() + gif_trailer()
  let demux = av_gif_open(stream).unwrap()
  assert_eq(demux.delays(), [7, 9])
  assert_eq(demux.pts(), [0L, 7L])
  assert_eq(demux.loop_count(), 0)
  let dec = gif_decoder_new()
  let shown : Array[Bytes] = []
  for packet in demux.packets() {
    shown.push(dec.decode(packet).unwrap())
  }
  assert_eq(shown.length(), 2)
  // every pixel is blue (B, G, R, A)
  assert_eq(shown[0][0:4].to_owned(), b"\xcc\x66\x33\xff")
  assert_eq(shown[0][8 * 4:8 * 4 + 4].to_owned(), b"\xcc\x66\x33\xff")
}
