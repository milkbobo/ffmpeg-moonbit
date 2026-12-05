///|
/// BMP against FFmpeg 9.0.3. The references are in scratch/bmp_ref/gen.sh:
/// testsrc2 (64x48, and a 5x3 request that libavfilter rounds to 4x2) written
/// by FFmpeg as BMP in each pixel format, the raw frames of the same pictures,
/// and FFmpeg's frame checksums of the BMP files. A pal8 frame is the PNG of
/// the GIF references converted to pal8; its raw file holds the 1024-byte
/// palette after the pixels.

///|
let bmp_ref_o_bgr24_bmp_b64 = b"Qk1OAAAAAAAAADYAAAAoAAAABAAAAAIAAAABABgAAAAAABgAAAAAAAAAAAAAAAAAAAAAAAAAAAD9AAD9/gAA/gAAAAD9AAD9/gAA/gAA"
let bmp_ref_o_bgr24_raw_b64 = b"AAD9AAD9/gAA/gAAAAD9AAD9/gAA/gAA"
let bmp_ref_o_bgra_bmp_b64 = b"Qk1WAAAAAAAAADYAAAAoAAAABAAAAAIAAAABACAAAAAAACAAAAAAAAAAAAAAAAAAAAAAAAAAAAD9/wAA/f/+AAD//gAA/wAA/f8AAP3//gAA//4AAP8="
let bmp_ref_o_bgra_raw_b64 = b"AAD9/wAA/f/+AAD//gAA/wAA/f8AAP3//gAA//4AAP8="
let bmp_ref_o_gray8_bmp_b64 = b"Qk0+BAAAAAAAADYEAAAoAAAABAAAAAIAAAABAAgAAAAAAAgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAEBAQACAgIAAwMDAAQEBAAFBQUABgYGAAcHBwAICAgACQkJAAoKCgALCwsADAwMAA0NDQAODg4ADw8PABAQEAAREREAEhISABMTEwAUFBQAFRUVABYWFgAXFxcAGBgYABkZGQAaGhoAGxsbABwcHAAdHR0AHh4eAB8fHwAgICAAISEhACIiIgAjIyMAJCQkACUlJQAmJiYAJycnACgoKAApKSkAKioqACsrKwAsLCwALS0tAC4uLgAvLy8AMDAwADExMQAyMjIAMzMzADQ0NAA1NTUANjY2ADc3NwA4ODgAOTk5ADo6OgA7OzsAPDw8AD09PQA+Pj4APz8/AEBAQABBQUEAQkJCAENDQwBEREQARUVFAEZGRgBHR0cASEhIAElJSQBKSkoAS0tLAExMTABNTU0ATk5OAE9PTwBQUFAAUVFRAFJSUgBTU1MAVFRUAFVVVQBWVlYAV1dXAFhYWABZWVkAWlpaAFtbWwBcXFwAXV1dAF5eXgBfX18AYGBgAGFhYQBiYmIAY2NjAGRkZABlZWUAZmZmAGdnZwBoaGgAaWlpAGpqagBra2sAbGxsAG1tbQBubm4Ab29vAHBwcABxcXEAcnJyAHNzcwB0dHQAdXV1AHZ2dgB3d3cAeHh4AHl5eQB6enoAe3t7AHx8fAB9fX0Afn5+AH9/fwCAgIAAgYGBAIKCggCDg4MAhISEAIWFhQCGhoYAh4eHAIiIiACJiYkAioqKAIuLiwCMjIwAjY2NAI6OjgCPj48AkJCQAJGRkQCSkpIAk5OTAJSUlACVlZUAlpaWAJeXlwCYmJgAmZmZAJqamgCbm5sAnJycAJ2dnQCenp4An5+fAKCgoAChoaEAoqKiAKOjowCkpKQApaWlAKampgCnp6cAqKioAKmpqQCqqqoAq6urAKysrACtra0Arq6uAK+vrwCwsLAAsbGxALKysgCzs7MAtLS0ALW1tQC2trYAt7e3ALi4uAC5ubkAurq6ALu7uwC8vLwAvb29AL6+vgC/v78AwMDAAMHBwQDCwsIAw8PDAMTExADFxcUAxsbGAMfHxwDIyMgAycnJAMrKygDLy8sAzMzMAM3NzQDOzs4Az8/PANDQ0ADR0dEA0tLSANPT0wDU1NQA1dXVANbW1gDX19cA2NjYANnZ2QDa2toA29vbANzc3ADd3d0A3t7eAN/f3wDg4OAA4eHhAOLi4gDj4+MA5OTkAOXl5QDm5uYA5+fnAOjo6ADp6ekA6urqAOvr6wDs7OwA7e3tAO7u7gDv7+8A8PDwAPHx8QDy8vIA8/PzAPT09AD19fUA9vb2APf39wD4+PgA+fn5APr6+gD7+/sA/Pz8AP39/QD+/v4A////AExMHR1MTB0d"
let bmp_ref_o_gray8_raw_b64 = b"TEwdHUxMHR0="
let bmp_ref_o_monob_bmp_b64 = b"Qk1GAAAAAAAAAD4AAAAoAAAABAAAAAIAAAABAAEAAAAAAAgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP///wBAAAAAAAAAAA=="
let bmp_ref_o_monob_raw_b64 = b"AEA="
let bmp_ref_o_rgb444le_bmp_b64 = b"Qk1SAAAAAAAAAEIAAAAoAAAABAAAAAIAAAABABAAAwAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAA8AAPAAAAAPAAAAAA8ADw8ADwAADwAPDwAPAA=="
let bmp_ref_o_rgb444le_raw_b64 = b"AA8ADw8ADwAADwAPDwAPAA=="
let bmp_ref_o_rgb555le_bmp_b64 = b"Qk1GAAAAAAAAADYAAAAoAAAABAAAAAIAAAABABAAAAAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAHwAfB8AHwAAfAB8HwAfAA=="
let bmp_ref_o_rgb555le_raw_b64 = b"AHwAfB8AHwAAfAB8HwAfAA=="
let bmp_ref_o_rgb565le_bmp_b64 = b"Qk1SAAAAAAAAAEIAAAAoAAAABAAAAAIAAAABABAAAwAAABAAAAAAAAAAAAAAAAAAAAAAAAAAAPgAAOAHAAAfAAAAAPgA+B8AHwAA+AD4HwAfAA=="
let bmp_ref_o_rgb565le_raw_b64 = b"APgA+B8AHwAA+AD4HwAfAA=="
let bmp_ref_s_bgr24_bmp_b64 = b"Qk12AgAAAAAAADYAAAAoAAAAEAAAAAwAAAABABgAAAAAAEACAAAAAAAAAAAAAAAAAAAAAAAAAAD9AAD9AAA+AAA+AH/+AH/+AC5uLo7OaIfGAAA1AH/+AH/+AH/+AH/+AClIVJSzAAD9AAD9AAA+AAA+AH/+AH/+AC5uLo7OaIfGAAA1AH/+AH/+AH/+AH/+AClIVJSzAAD9AAD9AAA+AAA+AH/+AH/+AD09AD09PgAAPgAAAH/+AH/+AH/+AH/+Pj4APj4AAAD9AAD9AAA+AAA+AH/+AH/+AD09AD09PgAAPgAAAH/+AH/+AH/+AH/+Pj4APj4AAAD9AAD9AAA+AAA+ADEjVqOVF4bmACaGAABSNILjnYqrDAAaDgBPjHzNKonaAB5vAAD9AAD9AAA+AAA+ADEjADEjF4bmF4bmNILjNILjDAAaDAAaDgBPDgBPKonaKonaAAD9AAD9AAA+AAA+AD4AAD4AAD09AD09PgAAPgAAPgAAPgAAPQA9PQA9Pj4APj4AAAD9AAD9AAA+AAA+AD4AAD4AAD09AD09PgAAPgAAPgAAPgAAPQA9PQA9Pj4APj4AAAD9AAD9AAA+AAA+AD4AAD4AAD09AD09PgAAPgAAPgAAPgAAPQA9PQA9Pj4APj4AAAD9AAD9AAA+AAA+AD4AAD4AAD09AD09PgAAPgAAPgAAPgAAPQA9PQA9Pj4APj4AAAD9AAD9AAD9AAD9AP4AAP4AAP39AP39/gAA/gAA/gAA/gAA/QD+/QD+//8A//8AAAD9AAD9AAD9AAD9AP4AAP4AAP39AP39/gAA/gAA/gAA/gAA/QD+/QD+//8A//8A"
let bmp_ref_s_bgr24_raw_b64 = b"AAD9AAD9AAD9AAD9AP4AAP4AAP39AP39/gAA/gAA/gAA/gAA/QD+/QD+//8A//8AAAD9AAD9AAD9AAD9AP4AAP4AAP39AP39/gAA/gAA/gAA/gAA/QD+/QD+//8A//8AAAD9AAD9AAA+AAA+AD4AAD4AAD09AD09PgAAPgAAPgAAPgAAPQA9PQA9Pj4APj4AAAD9AAD9AAA+AAA+AD4AAD4AAD09AD09PgAAPgAAPgAAPgAAPQA9PQA9Pj4APj4AAAD9AAD9AAA+AAA+AD4AAD4AAD09AD09PgAAPgAAPgAAPgAAPQA9PQA9Pj4APj4AAAD9AAD9AAA+AAA+AD4AAD4AAD09AD09PgAAPgAAPgAAPgAAPQA9PQA9Pj4APj4AAAD9AAD9AAA+AAA+ADEjADEjF4bmF4bmNILjNILjDAAaDAAaDgBPDgBPKonaKonaAAD9AAD9AAA+AAA+ADEjVqOVF4bmACaGAABSNILjnYqrDAAaDgBPjHzNKonaAB5vAAD9AAD9AAA+AAA+AH/+AH/+AD09AD09PgAAPgAAAH/+AH/+AH/+AH/+Pj4APj4AAAD9AAD9AAA+AAA+AH/+AH/+AD09AD09PgAAPgAAAH/+AH/+AH/+AH/+Pj4APj4AAAD9AAD9AAA+AAA+AH/+AH/+AC5uLo7OaIfGAAA1AH/+AH/+AH/+AH/+AClIVJSzAAD9AAD9AAA+AAA+AH/+AH/+AC5uLo7OaIfGAAA1AH/+AH/+AH/+AH/+AClIVJSz"
let bmp_ref_s_bgra_bmp_b64 = b"Qk02AwAAAAAAADYAAAAoAAAAEAAAAAwAAAABACAAAAAAAAADAAAAAAAAAAAAAAAAAAAAAAAAAAD9/wAA/f8AAD7/AAA+/wB//v8Af/7/AC5u/y6Ozv9oh8b/AAA1/wB//v8Af/7/AH/+/wB//v8AKUj/VJSz/wAA/f8AAP3/AAA+/wAAPv8Af/7/AH/+/wAubv8ujs7/aIfG/wAANf8Af/7/AH/+/wB//v8Af/7/AClI/1SUs/8AAP3/AAD9/wAAPv8AAD7/AH/+/wB//v8APT3/AD09/z4AAP8+AAD/AH/+/wB//v8Af/7/AH/+/z4+AP8+PgD/AAD9/wAA/f8AAD7/AAA+/wB//v8Af/7/AD09/wA9Pf8+AAD/PgAA/wB//v8Af/7/AH/+/wB//v8+PgD/Pj4A/wAA/f8AAP3/AAA+/wAAPv8AMSP/VqOV/xeG5v8AJob/AABS/zSC4/+diqv/DAAa/w4AT/+MfM3/Kona/wAeb/8AAP3/AAD9/wAAPv8AAD7/ADEj/wAxI/8Xhub/F4bm/zSC4/80guP/DAAa/wwAGv8OAE//DgBP/yqJ2v8qidr/AAD9/wAA/f8AAD7/AAA+/wA+AP8APgD/AD09/wA9Pf8+AAD/PgAA/z4AAP8+AAD/PQA9/z0APf8+PgD/Pj4A/wAA/f8AAP3/AAA+/wAAPv8APgD/AD4A/wA9Pf8APT3/PgAA/z4AAP8+AAD/PgAA/z0APf89AD3/Pj4A/z4+AP8AAP3/AAD9/wAAPv8AAD7/AD4A/wA+AP8APT3/AD09/z4AAP8+AAD/PgAA/z4AAP89AD3/PQA9/z4+AP8+PgD/AAD9/wAA/f8AAD7/AAA+/wA+AP8APgD/AD09/wA9Pf8+AAD/PgAA/z4AAP8+AAD/PQA9/z0APf8+PgD/Pj4A/wAA/f8AAP3/AAD9/wAA/f8A/gD/AP4A/wD9/f8A/f3//gAA//4AAP/+AAD//gAA//0A/v/9AP7///8A////AP8AAP3/AAD9/wAA/f8AAP3/AP4A/wD+AP8A/f3/AP39//4AAP/+AAD//gAA//4AAP/9AP7//QD+////AP///wD/"
let bmp_ref_s_bgra_raw_b64 = b"AAD9/wAA/f8AAP3/AAD9/wD+AP8A/gD/AP39/wD9/f/+AAD//gAA//4AAP/+AAD//QD+//0A/v///wD///8A/wAA/f8AAP3/AAD9/wAA/f8A/gD/AP4A/wD9/f8A/f3//gAA//4AAP/+AAD//gAA//0A/v/9AP7///8A////AP8AAP3/AAD9/wAAPv8AAD7/AD4A/wA+AP8APT3/AD09/z4AAP8+AAD/PgAA/z4AAP89AD3/PQA9/z4+AP8+PgD/AAD9/wAA/f8AAD7/AAA+/wA+AP8APgD/AD09/wA9Pf8+AAD/PgAA/z4AAP8+AAD/PQA9/z0APf8+PgD/Pj4A/wAA/f8AAP3/AAA+/wAAPv8APgD/AD4A/wA9Pf8APT3/PgAA/z4AAP8+AAD/PgAA/z0APf89AD3/Pj4A/z4+AP8AAP3/AAD9/wAAPv8AAD7/AD4A/wA+AP8APT3/AD09/z4AAP8+AAD/PgAA/z4AAP89AD3/PQA9/z4+AP8+PgD/AAD9/wAA/f8AAD7/AAA+/wAxI/8AMSP/F4bm/xeG5v80guP/NILj/wwAGv8MABr/DgBP/w4AT/8qidr/Kona/wAA/f8AAP3/AAA+/wAAPv8AMSP/VqOV/xeG5v8AJob/AABS/zSC4/+diqv/DAAa/w4AT/+MfM3/Kona/wAeb/8AAP3/AAD9/wAAPv8AAD7/AH/+/wB//v8APT3/AD09/z4AAP8+AAD/AH/+/wB//v8Af/7/AH/+/z4+AP8+PgD/AAD9/wAA/f8AAD7/AAA+/wB//v8Af/7/AD09/wA9Pf8+AAD/PgAA/wB//v8Af/7/AH/+/wB//v8+PgD/Pj4A/wAA/f8AAP3/AAA+/wAAPv8Af/7/AH/+/wAubv8ujs7/aIfG/wAANf8Af/7/AH/+/wB//v8Af/7/AClI/1SUs/8AAP3/AAD9/wAAPv8AAD7/AH/+/wB//v8ALm7/Lo7O/2iHxv8AADX/AH/+/wB//v8Af/7/AH/+/wApSP9UlLP/"
let bmp_ref_s_gray8_bmp_b64 = b"Qk32BAAAAAAAADYEAAAoAAAAEAAAAAwAAAABAAgAAAAAAMAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAEBAQACAgIAAwMDAAQEBAAFBQUABgYGAAcHBwAICAgACQkJAAoKCgALCwsADAwMAA0NDQAODg4ADw8PABAQEAAREREAEhISABMTEwAUFBQAFRUVABYWFgAXFxcAGBgYABkZGQAaGhoAGxsbABwcHAAdHR0AHh4eAB8fHwAgICAAISEhACIiIgAjIyMAJCQkACUlJQAmJiYAJycnACgoKAApKSkAKioqACsrKwAsLCwALS0tAC4uLgAvLy8AMDAwADExMQAyMjIAMzMzADQ0NAA1NTUANjY2ADc3NwA4ODgAOTk5ADo6OgA7OzsAPDw8AD09PQA+Pj4APz8/AEBAQABBQUEAQkJCAENDQwBEREQARUVFAEZGRgBHR0cASEhIAElJSQBKSkoAS0tLAExMTABNTU0ATk5OAE9PTwBQUFAAUVFRAFJSUgBTU1MAVFRUAFVVVQBWVlYAV1dXAFhYWABZWVkAWlpaAFtbWwBcXFwAXV1dAF5eXgBfX18AYGBgAGFhYQBiYmIAY2NjAGRkZABlZWUAZmZmAGdnZwBoaGgAaWlpAGpqagBra2sAbGxsAG1tbQBubm4Ab29vAHBwcABxcXEAcnJyAHNzcwB0dHQAdXV1AHZ2dgB3d3cAeHh4AHl5eQB6enoAe3t7AHx8fAB9fX0Afn5+AH9/fwCAgIAAgYGBAIKCggCDg4MAhISEAIWFhQCGhoYAh4eHAIiIiACJiYkAioqKAIuLiwCMjIwAjY2NAI6OjgCPj48AkJCQAJGRkQCSkpIAk5OTAJSUlACVlZUAlpaWAJeXlwCYmJgAmZmZAJqamgCbm5sAnJycAJ2dnQCenp4An5+fAKCgoAChoaEAoqKiAKOjowCkpKQApaWlAKampgCnp6cAqKioAKmpqQCqqqoAq6urAKysrACtra0Arq6uAK+vrwCwsLAAsbGxALKysgCzs7MAtLS0ALW1tQC2trYAt7e3ALi4uAC5ubkAurq6ALu7uwC8vLwAvb29AL6+vgC/v78AwMDAAMHBwQDCwsIAw8PDAMTExADFxcUAxsbGAMfHxwDIyMgAycnJAMrKygDLy8sAzMzMAM3NzQDOzs4Az8/PANDQ0ADR0dEA0tLSANPT0wDU1NQA1dXVANbW1gDX19cA2NjYANnZ2QDa2toA29vbANzc3ADd3d0A3t7eAN/f3wDg4OAA4eHhAOLi4gDj4+MA5OTkAOXl5QDm5uYA5+fnAOjo6ADp6ekA6urqAOvr6wDs7OwA7e3tAO7u7gDv7+8A8PDwAPHx8QDy8vIA8/PzAPT09AD19fUA9vb2APf39wD4+PgA+fn5APr6+gD7+/sA/Pz8AP39/QD+/v4A////AExMExOXlziXlweXl5eXLJdMTBMTl5c4l5cHl5eXlyyXTEwTE5eXODgHB5eXl5csLExMExOXlzg4BweXl5eXLCxMTBMTJZeXOAeXlwcal5csTEwTEyUll5eXlwcHGhqXl0xMExMlJTg4BwcHBxoaLCxMTBMTJSU4OAcHBwcaGiwsTEwTEyUlODgHBwcHGhosLExMExMlJTg4BwcHBxoaLCxMTExMlpbi4h0dHR1pabOzTExMTJaW4uIdHR0daWmzsw=="
let bmp_ref_s_gray8_raw_b64 = b"TExMTJaW4uIdHR0daWmzs0xMTEyWluLiHR0dHWlps7NMTBMTJSU4OAcHBwcaGiwsTEwTEyUlODgHBwcHGhosLExMExMlJTg4BwcHBxoaLCxMTBMTJSU4OAcHBwcaGiwsTEwTEyUll5eXlwcHGhqXl0xMExMll5c4B5eXBxqXlyxMTBMTl5c4OAcHl5eXlywsTEwTE5eXODgHB5eXl5csLExMExOXlziXlweXl5eXLJdMTBMTl5c4l5cHl5eXlyyX"
let bmp_ref_s_monob_bmp_b64 = b"Qk1uAAAAAAAAAD4AAAAoAAAAEAAAAAwAAAABAAEAAAAAADAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP///wBVFQAACKgAAEUUAAAIOAAAVUUAAAKCAABFBQAAAAAAAFEBAAAAAAAAVUUAACsDAAA="
let bmp_ref_s_monob_raw_b64 = b"KwNVRQAAUQEAAEUFAoJVRQg4RRQIqFUV"
let bmp_ref_s_pal8_bmp_b64 = b"Qk32BAAAAAAAADYEAAAoAAAAEAAAAAwAAAABAAgAAAAAAMAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAJAAAAEgAAABsAAAAkAAAALQAAADYAAAA/AAAJAAAACQkAAAkSAAAJGwAACSQAAAktAAAJNgAACT8AABIAAAASCQAAEhIAABIbAAASJAAAEi0AABI2AAASPwAAGwAAABsJAAAbEgAAGxsAABskAAAbLQAAGzYAABs/AAAkAAAAJAkAACQSAAAkGwAAJCQAACQtAAAkNgAAJD8AAC0AAAAtCQAALRIAAC0bAAAtJAAALS0AAC02AAAtPwAANgAAADYJAAA2EgAANhsAADYkAAA2LQAANjYAADY/AAA/AAAAPwkAAD8SAAA/GwAAPyQAAD8tAAA/NgAAPz8AFUAAABVACQAVQBIAFUAbABVAJAAVQC0AFUA2ABVAPwAVSQAAFUkJABVJEgAVSRsAFUkkABVJLQAVSTYAFUk/ABVSAAAVUgkAFVISABVSGwAVUiQAFVItABVSNgAVUj8AFVsAABVbCQAVWxIAFVsbABVbJAAVWy0AFVs2ABVbPwAVZAAAFWQJABVkEgAVZBsAFWQkABVkLQAVZDYAFWQ/ABVtAAAVbQkAFW0SABVtGwAVbSQAFW0tABVtNgAVbT8AFXYAABV2CQAVdhIAFXYbABV2JAAVdi0AFXY2ABV2PwAVfwAAFX8JABV/EgAVfxsAFX8kABV/LQAVfzYAFX8/ACqAAAAqgAkAKoASACqAGwAqgCQAKoAtACqANgAqgD8AKokAACqJCQAqiRIAKokbACqJJAAqiS0AKok2ACqJPwAqkgAAKpIJACqSEgAqkhsAKpIkACqSLQAqkjYAKpI/ACqbAAAqmwkAKpsSACqbGwAqmyQAKpstACqbNgAqmz8AKqQAACqkCQAqpBIAKqQbACqkJAAqpC0AKqQ2ACqkPwAqrQAAKq0JACqtEgAqrRsAKq0kACqtLQAqrTYAKq0/ACq2AAAqtgkAKrYSACq2GwAqtiQAKrYtACq2NgAqtj8AKr8AACq/CQAqvxIAKr8bACq/JAAqvy0AKr82ACq/PwA/wAAAP8AJAD/AEgA/wBsAP8AkAD/ALQA/wDYAP8A/AD/JAAA/yQkAP8kSAD/JGwA/ySQAP8ktAD/JNgA/yT8AP9IAAD/SCQA/0hIAP9IbAD/SJAA/0i0AP9I2AD/SPwA/2wAAP9sJAD/bEgA/2xsAP9skAD/bLQA/2zYAP9s/AD/kAAA/5AkAP+QSAD/kGwA/5CQAP+QtAD/kNgA/5D8AP+0AAD/tCQA/7RIAP+0bAD/tJAA/7S0AP+02AD/tPwA/9gAAP/YJAD/2EgA/9hsAP/YkAD/2LQA/9jYAP/Y/AD//AAA//wkAP/8SAD//GwA//yQAP/8tAD//NgA//z8AAcHBzg4Pz8/wMDAx8f4+PgHBwc4OD8/P8DAwMfH+Pj4BwcHODg/Pz/AwMDHx/j4+AECAggQChEKAEAAQQJQCFACAgEQEBISEkBAQEJCUFAIAQICCBAKERJAAEACQQhQUAICARAQEhIJAEBAQkJQEEgBAgIQCBEKEkBAQAJBCFAQAh8nHycSEicfJx9CQicfJwIBHxAnChEKJwAnAkFIJ0hBJwInCBISJ0AfQEJCJ1AnAEECCBARChEAQEABQghQCA=="
let bmp_ref_s_pal8_raw_b64 = b"AEECCBARChEAQEABQghQCEEnAicIEhInQB9AQkInUCcCAR8QJwoRCicAJwJBSCdIAh8nHycSEicfJx9CQicfJwECAhAIEQoSQEBAAkEIUBACAgEQEBISCQBAQEJCUBBIAQICCBAKERJAAEACQQhQUAICARAQEhISQEBAQkJQUAgBAgIIEAoRCgBAAEECUAhQBwcHODg/Pz/AwMDHx/j4+AcHBzg4Pz8/wMDAx8f4+PgHBwc4OD8/P8DAwMfH+Pj4AAAA/wAAJP8AAEj/AABs/wAAkP8AALT/AADY/wAA/P8AJAD/ACQk/wAkSP8AJGz/ACSQ/wAktP8AJNj/ACT8/wBIAP8ASCT/AEhI/wBIbP8ASJD/AEi0/wBI2P8ASPz/AGwA/wBsJP8AbEj/AGxs/wBskP8AbLT/AGzY/wBs/P8AkAD/AJAk/wCQSP8AkGz/AJCQ/wCQtP8AkNj/AJD8/wC0AP8AtCT/ALRI/wC0bP8AtJD/ALS0/wC02P8AtPz/ANgA/wDYJP8A2Ej/ANhs/wDYkP8A2LT/ANjY/wDY/P8A/AD/APwk/wD8SP8A/Gz/APyQ/wD8tP8A/Nj/APz8/1UAAP9VACT/VQBI/1UAbP9VAJD/VQC0/1UA2P9VAPz/VSQA/1UkJP9VJEj/VSRs/1UkkP9VJLT/VSTY/1Uk/P9VSAD/VUgk/1VISP9VSGz/VUiQ/1VItP9VSNj/VUj8/1VsAP9VbCT/VWxI/1VsbP9VbJD/VWy0/1Vs2P9VbPz/VZAA/1WQJP9VkEj/VZBs/1WQkP9VkLT/VZDY/1WQ/P9VtAD/VbQk/1W0SP9VtGz/VbSQ/1W0tP9VtNj/VbT8/1XYAP9V2CT/VdhI/1XYbP9V2JD/Vdi0/1XY2P9V2Pz/VfwA/1X8JP9V/Ej/Vfxs/1X8kP9V/LT/VfzY/1X8/P+qAAD/qgAk/6oASP+qAGz/qgCQ/6oAtP+qANj/qgD8/6okAP+qJCT/qiRI/6okbP+qJJD/qiS0/6ok2P+qJPz/qkgA/6pIJP+qSEj/qkhs/6pIkP+qSLT/qkjY/6pI/P+qbAD/qmwk/6psSP+qbGz/qmyQ/6pstP+qbNj/qmz8/6qQAP+qkCT/qpBI/6qQbP+qkJD/qpC0/6qQ2P+qkPz/qrQA/6q0JP+qtEj/qrRs/6q0kP+qtLT/qrTY/6q0/P+q2AD/qtgk/6rYSP+q2Gz/qtiQ/6rYtP+q2Nj/qtj8/6r8AP+q/CT/qvxI/6r8bP+q/JD/qvy0/6r82P+q/Pz//wAA//8AJP//AEj//wBs//8AkP//ALT//wDY//8A/P//JAD//yQk//8kSP//JGz//ySQ//8ktP//JNj//yT8//9IAP//SCT//0hI//9IbP//SJD//0i0//9I2P//SPz//2wA//9sJP//bEj//2xs//9skP//bLT//2zY//9s/P//kAD//5Ak//+QSP//kGz//5CQ//+QtP//kNj//5D8//+0AP//tCT//7RI//+0bP//tJD//7S0//+02P//tPz//9gA///YJP//2Ej//9hs///YkP//2LT//9jY///Y/P///AD///wk///8SP///Gz///yQ///8tP///Nj///z8/w=="
let bmp_ref_s_rgb444le_bmp_b64 = b"Qk3CAQAAAAAAAEIAAAAoAAAAEAAAAAwAAAABABAAAwAAAIABAAAAAAAAAAAAAAAAAAAAAAAAAA8AAPAAAAAPAAAAAA8ADwAEEQRwD4APMAejDYYMAASAD5EPcA+ADyAEpgwADwAPAAQABIAPgA8wB5MNlw0AA4APgA+AD4APMAWVCwAPAA8AAwAEgA+QDzADQAQEAAQAgA+AD4APkA8zAEQAAA8ADwAEAASAD4APQARABAQABACAD4APgA+AD0QARAAADwAPAAQRBDACtgqBDjAJAAWUD4kKAQIABIkNgg0wBwAPAA8ABAAEMAIwApIOgQ6DDoMOAQIBAgEFAQWTDpINAA8ADwADAAQwAEEAMANABAQABAADAAQAAwMEBDMARAAADwAPAAQABEAAQABABEAEBAAEAAQABAAEBAQERABEAAAPAA8ABBEEMABAAEADUQQDAAQABAAVAQMDBAREAFQBAA8ADwAEAARAAEAAQARABAQABAAEAAQABAQEBEQARAAADwAPAA8AD/AA8QDwD/APDwAfAA8ADwAPDx8P/wD/AAAPAA8ADwAP8ADwAPAP8A8PAA8ADwAPAA8PDw//AP8A"
let bmp_ref_s_rgb444le_raw_b64 = b"AA8ADwAPAA/wAPAA8A/wDw8ADwAPAA8ADw8PD/8A/wAADwAPAA8AD/AA8QDwD/APDwAfAA8ADwAPDx8P/wD/AAAPAA8ABAAEQABAAEAEQAQEAAQABAAEAAQEBAREAEQAAA8ADwAEEQQwAEAAQANRBAMABAAEABUBAwMEBEQAVAEADwAPAAQABEAAQABABEAEBAAEAAQABAAEBAQERABEAAAPAA8AAwAEMABBADADQAQEAAQAAwAEAAMDBAQzAEQAAA8ADwAEAAQwAjACkg6BDoMOgw4BAgECAQUBBZMOkg0ADwAPAAQRBDACtgqBDjAJAAWUD4kKAQIABIkNgg0wBwAPAA8ABAAEgA+AD0AEQAQEAAQAgA+AD4APgA9EAEQAAA8ADwADAASAD5APMANABAQABACAD4APgA+QDzMARAAADwAPAAQABIAPgA8wB5MNlw0AA4APgA+AD4APMAWVCwAPAA8ABBEEcA+ADzAHow2GDAAEgA+RD3APgA8gBKYM"
let bmp_ref_s_rgb555le_bmp_b64 = b"Qk22AQAAAAAAADYAAAAoAAAAEAAAAAwAAAABABAAAAAAAIABAAAAAAAAAAAAAAAAAAAAAAAAAHwAfAAgACAAfuB9wDglai1mABwAfuB9AH7gfaAkSl4AfAB8ACAAHAB+AH7AOEZmLWYAGAB+AH4AfgB+oCRrWgB8AHwAIAAgAH7gfQAd4CAIAAcAAH7gfQB+4H0IAecAAHwAfAAgABwAfgB+4CAAHQgACAAAfgB+AH4AfggBCAEAfAB8ACAAIMAQik4jdoBEACgGdjRWARACKPFpJW5gOAB8AHwAIAAcwBDAECN2I3IGcidyAQwCDAIoAiQlbiZuAHwAfAAgACAAAeAAAB3gIAgABwAIAAcACBwHIAgB5wAAfAB8ACAAHAABAAHgIAAdCAAIAAgACAAHIAgcCAEIAQB8AHwAIAAgAAHgAAAd4CAIAAcACAAHAAgcByAIAecAAHwAfAAgABwAAQAB4CAAHQgACAAIAAgAByAIHAgBCAEAfAB8AHwAfOAD4APgf+B/HwAfAB8AHwAffB98/wP/AwB8AHwAfAB84APgA+B/4H8fAB8AHwAfAB98H3z/A/8D"
let bmp_ref_s_rgb555le_raw_b64 = b"AHwAfAB8AHzgA+AD4H/gfx8AHwAfAB8AH3wffP8D/wMAfAB8AHwAfOAD4APgf+B/HwAfAB8AHwAffB98/wP/AwB8AHwAIAAcAAEAAeAgAB0IAAgACAAIAAcgCBwIAQgBAHwAfAAgACAAAeAAAB3gIAgABwAIAAcACBwHIAgB5wAAfAB8ACAAHAABAAHgIAAdCAAIAAgACAAHIAgcCAEIAQB8AHwAIAAgAAHgAAAd4CAIAAcACAAHAAgcByAIAecAAHwAfAAgABzAEMAQI3YjcgZyJ3IBDAIMAigCJCVuJm4AfAB8ACAAIMAQik4jdoBEACgGdjRWARACKPFpJW5gOAB8AHwAIAAcAH4AfuAgAB0IAAgAAH4AfgB+AH4IAQgBAHwAfAAgACAAfuB9AB3gIAgABwAAfuB9AH7gfQgB5wAAfAB8ACAAHAB+AH7AOEZmLWYAGAB+AH4AfgB+oCRrWgB8AHwAIAAgAH7gfcA4JWotZgAcAH7gfQB+4H2gJEpe"
let bmp_ref_s_rgb565le_bmp_b64 = b"Qk3CAQAAAAAAAEIAAAAoAAAAEAAAAAwAAAABABAAAwAAAIABAAAAAAAAAAAAAAAAAAAAAAAAAPgAAOAHAAAfAAAAAPgA+ABAAEDg+wD8YHGF1C3MADjg+wD84PsA/EBJqrwA+AD4AEAAOAD8APyAcWbMTcwAMAD8APwA/AD8YEmrtAD4APgAQABA4PsA/OA54EEIAAcA4PsA/OD7APzoAQcCAPgA+ABAADgA/AD8AELgOQgACAAA/AD8APwA/AgC6AEA+AD4AEAAQIAhKp0j7ECJAFAm7FSsASACUPHTRdwAcQD4APgAQAA4oCGAIUPsI+Qm5AfkARgCGAJQAkhl3EbcAPgA+ABAAEDgAQAC4DngQQgABwAIAAcACDgHQOgBBwIA+AD4AEAAOAAC4AEAQuA5CAAIAAgACAAHQAg4CALoAQD4APgAQABA4AEAAuA54EEIAAcACAAHAAg4B0DoAQcCAPgA+ABAADgAAuABAELgOQgACAAIAAgAB0AIOAgC6AEA+AD4APgA+OAH4Afg/+D/HwAfAB8AHwAf+B/4/wf/BwD4APgA+AD44AfgB+D/4P8fAB8AHwAfAB/4H/j/B/8H"
let bmp_ref_s_rgb565le_raw_b64 = b"APgA+AD4APjgB+AH4P/g/x8AHwAfAB8AH/gf+P8H/wcA+AD4APgA+OAH4Afg/+D/HwAfAB8AHwAf+B/4/wf/BwD4APgAQAA4AALgAQBC4DkIAAgACAAIAAdACDgIAugBAPgA+ABAAEDgAQAC4DngQQgABwAIAAcACDgHQOgBBwIA+AD4AEAAOAAC4AEAQuA5CAAIAAgACAAHQAg4CALoAQD4APgAQABA4AEAAuA54EEIAAcACAAHAAg4B0DoAQcCAPgA+ABAADigIYAhQ+wj5CbkB+QBGAIYAlACSGXcRtwA+AD4AEAAQIAhKp0j7ECJAFAm7FSsASACUPHTRdwAcQD4APgAQAA4APwA/ABC4DkIAAgAAPwA/AD8APwIAugBAPgA+ABAAEDg+wD84DngQQgABwDg+wD84PsA/OgBBwIA+AD4AEAAOAD8APyAcWbMTcwAMAD8APwA/AD8YEmrtAD4APgAQABA4PsA/GBxhdQtzAA44PsA/OD7APxASaq8"

///|
fn bmp_ref(name : String) -> Bytes raise {
  let b64 = match name {
    "o_bgr24.bmp" => bmp_ref_o_bgr24_bmp_b64
    "o_bgr24.raw" => bmp_ref_o_bgr24_raw_b64
    "o_bgra.bmp" => bmp_ref_o_bgra_bmp_b64
    "o_bgra.raw" => bmp_ref_o_bgra_raw_b64
    "o_gray8.bmp" => bmp_ref_o_gray8_bmp_b64
    "o_gray8.raw" => bmp_ref_o_gray8_raw_b64
    "o_monob.bmp" => bmp_ref_o_monob_bmp_b64
    "o_monob.raw" => bmp_ref_o_monob_raw_b64
    "o_rgb444le.bmp" => bmp_ref_o_rgb444le_bmp_b64
    "o_rgb444le.raw" => bmp_ref_o_rgb444le_raw_b64
    "o_rgb555le.bmp" => bmp_ref_o_rgb555le_bmp_b64
    "o_rgb555le.raw" => bmp_ref_o_rgb555le_raw_b64
    "o_rgb565le.bmp" => bmp_ref_o_rgb565le_bmp_b64
    "o_rgb565le.raw" => bmp_ref_o_rgb565le_raw_b64
    "s_bgr24.bmp" => bmp_ref_s_bgr24_bmp_b64
    "s_bgr24.raw" => bmp_ref_s_bgr24_raw_b64
    "s_bgra.bmp" => bmp_ref_s_bgra_bmp_b64
    "s_bgra.raw" => bmp_ref_s_bgra_raw_b64
    "s_gray8.bmp" => bmp_ref_s_gray8_bmp_b64
    "s_gray8.raw" => bmp_ref_s_gray8_raw_b64
    "s_monob.bmp" => bmp_ref_s_monob_bmp_b64
    "s_monob.raw" => bmp_ref_s_monob_raw_b64
    "s_pal8.bmp" => bmp_ref_s_pal8_bmp_b64
    "s_pal8.raw" => bmp_ref_s_pal8_raw_b64
    "s_rgb444le.bmp" => bmp_ref_s_rgb444le_bmp_b64
    "s_rgb444le.raw" => bmp_ref_s_rgb444le_raw_b64
    "s_rgb555le.bmp" => bmp_ref_s_rgb555le_bmp_b64
    "s_rgb555le.raw" => bmp_ref_s_rgb555le_raw_b64
    "s_rgb565le.bmp" => bmp_ref_s_rgb565le_bmp_b64
    "s_rgb565le.raw" => bmp_ref_s_rgb565le_raw_b64
    _ => fail("no such reference: \{name}")
  }
  @libavutil.av_base64_decode(b64, 65536).unwrap()
}

///|
fn bmp_md5(data : Bytes) -> String {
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
/// Decode a reference file and compare the picture with FFmpeg's frame.
/// A `pal8` checksum covers the palette too, in the B, G, R, A order of
/// FFmpeg's rawvideo output.
fn bmp_check_decode(
  stem : String,
  width : Int32,
  height : Int32,
  size : Int,
  pix_fmt : String,
  md5 : String,
) -> Unit raise {
  let data = bmp_ref(stem + ".bmp")
  let image = @libavcodec.av_bmp_decode(data).unwrap()
  assert_eq(image.width, width)
  assert_eq(image.height, height)
  assert_eq(image.pix_fmt, pix_fmt)
  let frame = if size == height.to_int() * ((width.to_int() + 7) / 8) {
    // the 1-bit checksums are of the packed bits again
    let bits : Array[Byte] = []
    for y in 0..<height.to_int() {
      let mut byte = 0
      let mut filled = 0
      for x in 0..<width.to_int() {
        byte = byte * 2 + image.pixels[y * width.to_int() + x].to_int()
        filled = filled + 1
        if filled == 8 {
          bits.push(byte.to_byte())
          byte = 0
          filled = 0
        }
      }
      if filled > 0 {
        bits.push((byte << (8 - filled)).to_byte())
      }
    }
    Bytes::from_array(bits)
  } else if pix_fmt == "pal8" && size == width.to_int() * height.to_int() + 1024 {
    // the palette: R, G, B, A here, B, G, R, A there
    let pal : Array[Byte] = []
    for i in 0..<256 {
      pal.push(image.palette[i * 4 + 2])
      pal.push(image.palette[i * 4 + 1])
      pal.push(image.palette[i * 4])
      pal.push(image.palette[i * 4 + 3])
    }
    image.pixels + Bytes::from_array(pal)
  } else {
    image.pixels
  }
  assert_eq(frame.length(), size)
  assert_eq(bmp_md5(frame), md5)
}

///|
/// Encode the raw frame of a reference picture and compare with the BMP
/// FFmpeg wrote from it.
fn bmp_check_encode(
  bmp : String,
  raw : String,
  width : Int32,
  height : Int32,
  pix_fmt : String,
) -> Unit raise {
  let frame = bmp_ref(raw + ".raw")
  let want = bmp_ref(bmp + ".bmp")
  let (pixels, palette) = if frame.length() == width.to_int() * height.to_int() + 1024 {
    let pal : Array[Byte] = []
    // the raw palette is R, G, B, A, as the encoder takes it
    for i in 0..<256 {
      pal.push(frame[width.to_int() * height.to_int() + i * 4])
      pal.push(frame[width.to_int() * height.to_int() + i * 4 + 1])
      pal.push(frame[width.to_int() * height.to_int() + i * 4 + 2])
      pal.push(frame[width.to_int() * height.to_int() + i * 4 + 3])
    }
    (frame[0:width.to_int() * height.to_int()].to_owned(), Bytes::from_array(pal))
  } else {
    (frame, b"")
  }
  assert_eq(
    @libavcodec.av_bmp_encode(pixels, width, height, pix_fmt, palette=palette).unwrap(),
    want,
  )
  // and the file decodes back to the frame
  let image = @libavcodec.av_bmp_decode(want).unwrap()
  // (a 1-bit file decodes to one byte per pixel, not back to the packed bits)
  if pix_fmt != "monob" {
    assert_eq(image.pixels, pixels)
  }
}

///|
test "bmp: FFmpeg's files decode to FFmpeg's frames" {
  bmp_check_decode("s_bgra", 16, 12, 768, "bgra", "78357bd632927fbeec01fbcc10e6ac0d")
  bmp_check_decode("s_bgr24", 16, 12, 576, "bgr24", "b6288c84e5da06c4d3b72599737aad0c")
  bmp_check_decode("s_rgb565le", 16, 12, 384, "rgb565le", "ad7164cb079b2e0484165033cac0a20b")
  bmp_check_decode("s_rgb555le", 16, 12, 384, "rgb555le", "818353d30a5f5bedfbaa2ed70f6bf13b")
  bmp_check_decode("s_rgb444le", 16, 12, 384, "rgb444le", "6071ff3a8316d9bed2d348f2a52d0a53")
  bmp_check_decode("s_gray8", 16, 12, 192, "pal8", "2f17e22bd09c1e2e1913eeabc94f48f4")
  bmp_check_decode("s_monob", 16, 12, 24, "pal8", "ba4c152ab00c6f150978fdda86dbe103")
  bmp_check_decode("s_pal8", 16, 12, 1216, "pal8", "2ce6a171048d83217f429544a4bee8f7")
  bmp_check_decode("o_bgra", 4, 2, 32, "bgra", "182909e5b0564fcf5e7fcdec347385d5")
  bmp_check_decode("o_bgr24", 4, 2, 24, "bgr24", "f2bd19474de54eb9a54b3a97a4099212")
  bmp_check_decode("o_rgb565le", 4, 2, 16, "rgb565le", "72be64065953e9931ae800150d6a248e")
  bmp_check_decode("o_gray8", 4, 2, 8, "pal8", "247fdefd80cf29cb92ee86f741322c82")
}

///|
test "bmp: the encoder gives FFmpeg's files from the same frames" {
  bmp_check_encode("s_bgra", "s_bgra", 16, 12, "bgra")
  bmp_check_encode("s_bgr24", "s_bgr24", 16, 12, "bgr24")
  bmp_check_encode("s_rgb565le", "s_rgb565le", 16, 12, "rgb565le")
  bmp_check_encode("s_rgb555le", "s_rgb555le", 16, 12, "rgb555le")
  bmp_check_encode("s_rgb444le", "s_rgb444le", 16, 12, "rgb444le")
  bmp_check_encode("s_gray8", "s_gray8", 16, 12, "gray8")
  bmp_check_encode("s_monob", "s_monob", 16, 12, "monob")
  bmp_check_encode("s_pal8", "s_pal8", 16, 12, "pal8")
  bmp_check_encode("o_bgra", "o_bgra", 4, 2, "bgra")
  bmp_check_encode("o_bgr24", "o_bgr24", 4, 2, "bgr24")
  bmp_check_encode("o_rgb565le", "o_rgb565le", 4, 2, "rgb565le")
  bmp_check_encode("o_rgb555le", "o_rgb555le", 4, 2, "rgb555le")
  bmp_check_encode("o_rgb444le", "o_rgb444le", 4, 2, "rgb444le")
  bmp_check_encode("o_gray8", "o_gray8", 4, 2, "gray8")
  bmp_check_encode("o_monob", "o_monob", 4, 2, "monob")
}

///|
/// The file header, a 40-byte information header and `colors` palette
/// entries of B, G, R, 0 (entry `i` is 40i, 50i, 60i), and `colors` as the
/// number of colors used.
fn bmp_file_header(
  width : Int,
  height : Int,
  depth : Int,
  comp : Int,
  colors : Int,
  image_bytes : Int,
) -> Array[Byte] {
  let out : Array[Byte] = []
  for b in b"BM" {
    out.push(b)
  }
  tb_le32(out, 54 + colors * 4 + image_bytes)
  tb_le16(out, 0)
  tb_le16(out, 0)
  tb_le32(out, 54 + colors * 4)
  tb_le32(out, 40)
  tb_le32(out, width)
  tb_le32(out, height)
  tb_le16(out, 1)
  tb_le16(out, depth)
  tb_le32(out, comp)
  for _i in 0..<3 {
    tb_le32(out, 0)
  }
  // biClrUsed, biClrImportant
  tb_le32(out, colors)
  tb_le32(out, 0)
  for i in 0..<colors {
    out.push((i * 40).to_byte())
    out.push((i * 50).to_byte())
    out.push((i * 60).to_byte())
    out.push(0)
  }
  out
}

///|
fn tb_le32(out : Array[Byte], v : Int) -> Unit {
  for i in 0..<4 {
    out.push(((v >> (8 * i)) & 0xff).to_byte())
  }
}

///|
fn tb_le16(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xff).to_byte())
  out.push(((v >> 8) & 0xff).to_byte())
}

///|
/// A stream appended to a header.
fn bmp_with(header : Array[Byte], stream : Bytes) -> Bytes {
  let out : Array[Byte] = []
  for b in header {
    out.push(b)
  }
  for b in stream {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
test "bmp: run-length, top-down and OS/2 files" {
  // a 4x2, 8-bit run-length picture: the stream gives the lower row first,
  // a run of three pixels of color 1 and one of color 2, then the upper row
  // as an absolute run 3, 3, 4, 4
  let rle8 = bmp_file_header(4, 2, 8, 1, 4, 15)
  let pixels = b"\x03\x03\x04\x04\x01\x01\x01\x02"
  let image = @libavcodec.av_bmp_decode(bmp_with(rle8, b"\x03\x01\x01\x02\x00\x00\x00\x04\x03\x03\x04\x04\x00\x00\x00\x01")).unwrap()
  assert_eq(image.pix_fmt, "pal8")
  assert_eq(image.pixels, pixels)
  // a stream that just ends gives the picture (FFmpeg only warns)
  assert_eq(
    @libavcodec.av_bmp_decode(bmp_with(rle8, b"\x03\x01\x01\x02\x00\x00\x00\x04\x03\x03\x04\x04")).unwrap().pixels,
    pixels,
  )
  // a delta moves to the second pixel of the upper row before a short run
  assert_eq(
    @libavcodec.av_bmp_decode(
      bmp_with(rle8, b"\x03\x01\x01\x02\x00\x00\x00\x02\x01\x00\x02\x04\x00\x00\x00\x01"),
    ).unwrap().pixels,
    b"\x00\x04\x04\x00\x01\x01\x01\x02",
  )
  // the same picture stored top down (a negative height): the stream gives
  // the upper row first
  let top_down = bmp_file_header(4, -2, 8, 1, 4, 15)
  assert_eq(
    @libavcodec.av_bmp_decode(bmp_with(top_down, b"\x00\x04\x03\x03\x04\x04\x00\x00\x03\x01\x01\x02\x00\x00\x00\x01")).unwrap().pixels,
    pixels,
  )
  // a 4-bit run-length picture: the lower row is 1, 2, 1, 2, the upper one
  // an absolute run 2, 3, 4 with the pad byte of an odd count
  let rle4 = bmp_file_header(4, 4, 4, 2, 16, 14)
  assert_eq(
    @libavcodec.av_bmp_decode(bmp_with(rle4, b"\x04\x12\x00\x00\x00\x03\x23\x45\x00\x00\x00\x00\x00\x01")).unwrap().pixels,
    b"\x00\x00\x00\x00\x00\x00\x00\x00\x02\x03\x04\x00\x01\x02\x01\x02",
  )
  // a stream that does not end cleanly is refused, as in FFmpeg
  assert_true(@libavcodec.av_bmp_decode(bmp_with(rle4, b"\x04\x12\x00\x00\x00\x03\x23\x45\x00")) is Err(_))
  // an OS/2 header of 12 bytes has no compression field and no palette
  let os2 : Array[Byte] = []
  for b in b"BM" {
    os2.push(b)
  }
  tb_le32(os2, 26 + 24)
  tb_le16(os2, 0)
  tb_le16(os2, 0)
  tb_le32(os2, 26)
  tb_le32(os2, 12)
  tb_le16(os2, 4)
  tb_le16(os2, 2)
  tb_le16(os2, 1)
  tb_le16(os2, 24)
  let rows : Array[Byte] = []
  for i in 0..<8 {
    rows.push((i * 7).to_byte())
    rows.push((i * 11).to_byte())
    rows.push((i * 13).to_byte())
  }
  let old = @libavcodec.av_bmp_decode(bmp_with(os2, Bytes::from_array(rows))).unwrap()
  assert_eq(old.pix_fmt, "bgr24")
  assert_eq(old.pixels.length(), 24)
  // the rows are stored from the bottom up: the decoded picture starts
  // with the first pixel of the last stored row
  assert_eq(old.pixels[0:3].to_owned(), Bytes::from_array(rows[12:15].to_owned()))
}

///|
test "bmp: what is refused" {
  assert_true(@libavcodec.av_bmp_decode(b"") is Err(_))
  assert_true(@libavcodec.av_bmp_decode(b"BA") is Err(_))
  // no information header
  assert_true(@libavcodec.av_bmp_decode(b"BM" + Bytes::make(40, 0)) is Err(_))
  // an unsupported information header size
  let odd : Array[Byte] = []
  for b in b"BM" {
    odd.push(b)
  }
  tb_le32(odd, 100)
  tb_le16(odd, 0)
  tb_le16(odd, 0)
  tb_le32(odd, 54)
  tb_le32(odd, 13)
  assert_true(@libavcodec.av_bmp_decode(Bytes::from_array(odd)) is Err(_))
  // a 1-bit picture without a palette
  let bare = bmp_file_header(4, 2, 1, 0, 0, 4)
  assert_true(@libavcodec.av_bmp_decode(bmp_with(bare, b"\x00\x00\x00\x00")) is Err(_))
  // a picture with too little data
  let short = bmp_file_header(64, 48, 24, 0, 0, 100)
  assert_true(@libavcodec.av_bmp_decode(bmp_with(short, Bytes::make(100, 0))) is Err(_))
  assert_true(@libavcodec.av_bmp_encode(b"", 4, 2, "bgra") is Err(_))
  assert_true(@libavcodec.av_bmp_encode(Bytes::make(32, 0), 4, 2, "yuv420p") is Err(_))
  assert_true(@libavcodec.av_bmp_encode(Bytes::make(16, 0), 4, 2, "pal8") is Err(_))
}

