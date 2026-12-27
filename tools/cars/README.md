The app's car pictures (`assets/cars`) and the website's studio photos are rendered with Blender 5.3 from
"Generic passenger car pack" by Comrade1280 (CC BY 4.0, https://sketchfab.com/3d-models/20f9af9b8a404d5cb022ac6fe87f21f5).
Download it as `pack.glb`, then:

    blender -b --python cloth.py -- pack.glb cover.npz                      # the dust cover
    blender -b --python final.py -- pack.glb cover.npz out 1000 40 Cover Laptop Adapter Sedan:blue,white,silver,gray,black,red,orange,green,lit ...
    python3 pack.py out ../../assets/cars                                   # soft edges, lamps, HEIC
    blender -b --python photo.py -- pack.glb out 2400 72 off:app.png on:app.png     # website; then the same with: tail

Set `DEV=GPU` to use the graphics chip.
