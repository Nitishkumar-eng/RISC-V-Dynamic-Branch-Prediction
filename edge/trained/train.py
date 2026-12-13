"""Train with training-set statistics only. Export hardware-ready integers."""
import json
from pathlib import Path
import numpy as np
from sklearn.datasets import load_iris
from sklearn.model_selection import train_test_split
from sklearn.neural_network import MLPClassifier
from sklearn.preprocessing import StandardScaler

x,y = load_iris(return_X_y=True)
train,test = train_test_split(np.arange(len(y)),test_size=30,stratify=y,random_state=42)
scaler = StandardScaler().fit(x[train])
z = scaler.transform(x)
net = MLPClassifier(hidden_layer_sizes=(4,), solver='lbfgs', random_state=17,
                    alpha=0.1, max_iter=2000).fit(z[train], y[train])
vectors = np.clip(np.rint(16*z[test]),-128,127).astype(int)
layers = []
for i,(w,b) in enumerate(zip(net.coefs_,net.intercepts_)):
    # Input and hidden activation scales are 16 and 8. Output scale is 4.
    scale = 2**int(np.floor(np.log2(127/np.max(np.abs(w)))))
    weights = np.rint(w*scale).astype(int)
    biases = np.rint(b*scale*(16 if i==0 else 8)).astype(int)
    if i==1:
        weights = np.pad(weights,((0,0),(0,1)))
        biases = np.append(biases,0)
    layers.append(dict(columns=weights.tolist(),bias=biases.tolist(),shift=int(np.log2(scale))+1))
artifact = dict(layers=layers,test_indices=test.tolist(),features=vectors.tolist(),
                labels=y[test].tolist(),float_predictions=net.predict(z[test]).tolist(),
                mean=scaler.mean_.tolist(),std=scaler.scale_.tolist())
Path(__file__).with_name('iris.json').write_text(json.dumps(artifact,indent=2)+'\n')
