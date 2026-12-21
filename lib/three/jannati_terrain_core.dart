import 'dart:math' as math;

enum JannatiTerrainBiome { meadow, coast, cliff }
class JannatiTerrainVertex {
  final double x,y,z,normalX,normalY,normalZ;
  final JannatiTerrainBiome biome;
  const JannatiTerrainVertex({required this.x,required this.y,required this.z,required this.normalX,required this.normalY,required this.normalZ,this.biome=JannatiTerrainBiome.meadow});
}
class JannatiTerrainTriangle { final int a,b,c; const JannatiTerrainTriangle(this.a,this.b,this.c); }
class JannatiTerrainMesh {
  final List<JannatiTerrainVertex> vertices; final List<JannatiTerrainTriangle> triangles;
  const JannatiTerrainMesh({required this.vertices,required this.triangles});
  int get vertexCount=>vertices.length; int get triangleCount=>triangles.length;
}
class JannatiTerrainSample {
  final double height,normalX,normalY,normalZ; final JannatiTerrainBiome biome;
  const JannatiTerrainSample({required this.height,required this.normalX,required this.normalY,required this.normalZ,required this.biome});
}

/// Connected polygon terrain. One deterministic height field drives both
/// generated mesh vertices and the runtime surface query.
class JannatiTerrainCore {
  final List<List<double>> boundary; final int seed;
  final double baseHeight,broadRelief,mediumRelief,fineRelief,coastDrop,coastWidth,coastTerraceStep,maxEdgeLength,lookupCellSize;
  final double Function(double x,double z,double naturalHeight)? heightModifier;
  late final List<JannatiTerrainTriangle> _sourceTriangles; late final JannatiTerrainMesh mesh;
  late final Map<String,List<int>> _triangleLookup;
  late final int constructionMilliseconds;
  JannatiTerrainCore({required List<List<double>> boundary,this.seed=0x4A414E,this.baseHeight=-2.15,this.broadRelief=0.72,this.mediumRelief=0.20,this.fineRelief=0.06,this.coastDrop=0.42,this.coastWidth=8.0,this.coastTerraceStep=0.14,this.maxEdgeLength=5.0,this.lookupCellSize=8.0,this.heightModifier})
    : boundary=List<List<double>>.unmodifiable(boundary.map((p)=>List<double>.unmodifiable(p))) {
    final watch=Stopwatch()..start();
    for(final v in [baseHeight,broadRelief,mediumRelief,fineRelief,coastDrop,coastWidth,coastTerraceStep,maxEdgeLength,lookupCellSize]) { if(!v.isFinite) throw ArgumentError.value(v,'terrain parameter'); }
    if(broadRelief<0||mediumRelief<0||fineRelief<0||coastDrop<0||coastWidth<=0||coastTerraceStep<=0||maxEdgeLength<=0||lookupCellSize<=0) throw ArgumentError('invalid terrain parameters');
    _validateBoundary(); _sourceTriangles=_triangulateBoundary(); mesh=_buildMesh(); _triangleLookup=_buildTriangleLookup();
    constructionMilliseconds=watch.elapsedMilliseconds;
  }
  void _validateBoundary() {
    if(boundary.length<3) throw ArgumentError('boundary needs at least three points');
    for(final p in boundary) { if(p.length<2||!p[0].isFinite||!p[1].isFinite) throw ArgumentError('boundary points must contain finite X/Z values'); }
    if(_area(boundary).abs()<1e-8) throw ArgumentError('boundary area must be non-zero');
    for(var i=0;i<boundary.length;i++){final a=boundary[i],b=boundary[(i+1)%boundary.length];if((a[0]-b[0]).abs()+(a[1]-b[1]).abs()<1e-8)throw ArgumentError('zero-length boundary edge');}
  }
  static double _area(List<List<double>> p){var v=0.0;for(var i=0;i<p.length;i++){final a=p[i],b=p[(i+1)%p.length];v+=a[0]*b[1]-b[0]*a[1];}return v*0.5;}
  static double _cross(double ax,double az,double bx,double bz,double cx,double cz)=>(bx-ax)*(cz-az)-(bz-az)*(cx-ax);
  static bool _inTri(double x,double z,List<double>a,List<double>b,List<double>c){
    const e=1e-9;final d1=_cross(a[0],a[1],b[0],b[1],x,z),d2=_cross(b[0],b[1],c[0],c[1],x,z),d3=_cross(c[0],c[1],a[0],a[1],x,z);
    return !((d1< -e||d2< -e||d3< -e)&&(d1>e||d2>e||d3>e));
  }
  List<JannatiTerrainTriangle> _triangulateBoundary(){
    final pts=boundary.map((p)=><double>[p[0],p[1]]).toList();if(_area(pts)<0){pts.setRange(0,pts.length,pts.reversed);}
    final rem=List<int>.generate(pts.length,(i)=>i),out=<JannatiTerrainTriangle>[];var guard=pts.length*pts.length;
    while(rem.length>3&&guard-->0){var clipped=false;for(var i=0;i<rem.length;i++){
      final prev=rem[(i-1+rem.length)%rem.length],cur=rem[i],next=rem[(i+1)%rem.length],a=pts[prev],b=pts[cur],c=pts[next];
      if(_cross(a[0],a[1],b[0],b[1],c[0],c[1])<=1e-9)continue;
      var occupied=false;for(final k in rem){if(k==prev||k==cur||k==next)continue;final p=pts[k];if(_inTri(p[0],p[1],a,b,c)){occupied=true;break;}}
      if(occupied)continue;out.add(JannatiTerrainTriangle(prev,cur,next));rem.removeAt(i);clipped=true;break;
    }if(!clipped)throw ArgumentError('boundary must be a simple non-self-intersecting polygon');}
    if(rem.length==3)out.add(JannatiTerrainTriangle(rem[0],rem[1],rem[2]));return List.unmodifiable(out);
  }
  double signedDistanceAt(double x,double z){
    if(!x.isFinite||!z.isFinite)return double.negativeInfinity;var inside=false,near2=double.infinity;
    for(var i=0;i<boundary.length;i++){final a=boundary[i],b=boundary[(i+1)%boundary.length],dx=b[0]-a[0],dz=b[1]-a[1],len2=dx*dx+dz*dz;
      final t=len2<=1e-12?0.0:(((x-a[0])*dx+(z-a[1])*dz)/len2).clamp(0.0,1.0).toDouble();
      final ox=x-(a[0]+t*dx),oz=z-(a[1]+t*dz);near2=math.min(near2,ox*ox+oz*oz);
      if((a[1]>z)!=(b[1]>z)){final crossX=a[0]+dx*(z-a[1])/dz;if(x<crossX)inside=!inside;}
    }final d=math.sqrt(near2);return d<=1e-7?0.0:(inside?d:-d);
  }
  static double _smooth(double v){final t=v.clamp(0.0,1.0).toDouble();return t*t*(3-2*t);}
  static int _hash(int x,int z,int seed){var v=x*0x1f1f1f1f^z*0x5f356495^seed;v=(v^(v>>16))*0x45d9f3b;v=(v^(v>>16))*0x45d9f3b;return v^(v>>16);}
  double _lattice(int x,int z)=>((_hash(x,z,seed)&0x7fffffff)/0x7fffffff)*2-1;
  double _noise(double x,double z,double scale){final sx=x/scale,sz=z/scale,ix=sx.floor(),iz=sz.floor(),fx=_smooth(sx-ix),fz=_smooth(sz-iz);
    final a=_lattice(ix,iz),b=_lattice(ix+1,iz),c=_lattice(ix,iz+1),d=_lattice(ix+1,iz+1),top=a+(b-a)*fx,bottom=c+(d-c)*fx;return top+(bottom-top)*fz;}
  /// Directional coastal modulation adapted from GeminIsland's coast-warp and cliff-factor profiles.
  double coastWarpAt(double x,double z){
    final theta=math.atan2(z,x);
    return 2.2*math.cos(2*theta+1.55)+1.9*math.sin(3*theta+0.75)+1.3*math.cos(4*theta+3.08)+0.9*math.sin(5*theta-0.85)+0.6*math.cos(7*theta+0.4);
  }
  double coastCliffFactorAt(double x,double z){
    final theta=math.atan2(z,x);
    return (0.48+0.58*math.sin(3*theta-0.4)+0.34*math.cos(5*theta+1.1)).clamp(0.0,1.0).toDouble();
  }
  double _coastOffsetAtDistance(double x,double z,double d){
    if(d<=0)return -coastDrop;
    final localWidth=(coastWidth+coastWarpAt(x,z)).clamp(coastWidth*0.45,coastWidth*1.8).toDouble();
    final beach=-coastDrop*(1-_smooth(d/localWidth));
    final cliff=coastCliffFactorAt(x,z)*0.28;
    final terrace=((beach/coastTerraceStep).round()*coastTerraceStep).clamp(-coastDrop,0.0).toDouble();
    return beach*(1-cliff)+terrace*cliff;
  }
  double coastOffsetAt(double x,double z)=>_coastOffsetAtDistance(x,z,signedDistanceAt(x,z));
  double baseHeightAt(double x,double z)=>_baseHeightAtDistance(x,z,signedDistanceAt(x,z));
  double _baseHeightAtDistance(double x,double z,double d){if(d<0)return baseHeight;final fineX=x+_noise(x-31.7,z+11.9,28.0)*1.8;final fineZ=z+_noise(x+7.3,z-43.1,28.0)*1.8;final broad=_noise(x,z,34)*broadRelief;final medium=_noise(x+17.3,z-9.1,13)*mediumRelief;final fine=_noise(fineX-23.7,fineZ+31.1,6.2)*fineRelief;return baseHeight+broad+medium+fine+_coastOffsetAtDistance(x,z,d);}
  /// Final surface height; the optional modifier is also baked into mesh vertices.
  double heightAt(double x,double z){final natural=baseHeightAt(x,z);return heightModifier?.call(x,z,natural)??natural;}
  JannatiTerrainBiome biomeAt(double x,double z)=>_biomeAtDistance(x,z,signedDistanceAt(x,z));
  JannatiTerrainBiome _biomeAtDistance(double x,double z,double d){final localWidth=(coastWidth+coastWarpAt(x,z)).clamp(coastWidth*0.45,coastWidth*1.8).toDouble();return d<=0||d<localWidth*0.55?JannatiTerrainBiome.coast:JannatiTerrainBiome.meadow;}
  JannatiTerrainMesh _buildMesh(){
    var longest=0.0;for(final t in _sourceTriangles){final a=boundary[t.a],b=boundary[t.b],c=boundary[t.c];double edge(List<double>p,List<double>q)=>math.sqrt(math.pow(p[0]-q[0],2)+math.pow(p[1]-q[1],2));longest=math.max(longest,math.max(edge(a,b),math.max(edge(b,c),edge(c,a))));}
    final n=math.max(1,(longest/maxEdgeLength).ceil()),verts=<JannatiTerrainVertex>[],faces=<JannatiTerrainTriangle>[],lookup=<String,int>{},sums=<List<double>>[];
    int add(double x,double z){final key=(x*1e6).round().toString()+':'+(z*1e6).round().toString(),found=lookup[key];if(found!=null)return found;final id=verts.length;final d=signedDistanceAt(x,z),natural=_baseHeightAtDistance(x,z,d);verts.add(JannatiTerrainVertex(x:x,y:heightModifier?.call(x,z,natural)??natural,z:z,normalX:0,normalY:0,normalZ:0,biome:_biomeAtDistance(x,z,d)));sums.add([0,0,0]);lookup[key]=id;return id;}
    for(final src in _sourceTriangles){final a=boundary[src.a],b=boundary[src.b],c=boundary[src.c],local=<String,int>{};
      int point(int i,int j){final key=i.toString()+':'+j.toString();return local.putIfAbsent(key,(){final u=i/n,v=j/n;return add(a[0]*(1-u-v)+b[0]*u+c[0]*v,a[1]*(1-u-v)+b[1]*u+c[1]*v);});}
      for(var i=0;i<n;i++){for(var j=0;j<n-i;j++){final p00=point(i,j),p10=point(i+1,j),p01=point(i,j+1);faces.add(JannatiTerrainTriangle(p00,p01,p10));if(i+j<=n-2){final p11=point(i+1,j+1);faces.add(JannatiTerrainTriangle(p10,p01,p11));}}}
    }
    for(final f in faces){final a=verts[f.a],b=verts[f.b],c=verts[f.c],abx=b.x-a.x,aby=b.y-a.y,abz=b.z-a.z,acx=c.x-a.x,acy=c.y-a.y,acz=c.z-a.z;
      var nx=aby*acz-abz*acy,ny=abz*acx-abx*acz,nz=abx*acy-aby*acx;final len=math.sqrt(nx*nx+ny*ny+nz*nz);if(!len.isFinite||len<=1e-12)continue;if(ny<0){nx=-nx;ny=-ny;nz=-nz;}
      for(final id in [f.a,f.b,f.c]){sums[id][0]+=nx;sums[id][1]+=ny;sums[id][2]+=nz;}
    }
    final done=<JannatiTerrainVertex>[];for(var i=0;i<verts.length;i++){final s=sums[i],len=math.sqrt(s[0]*s[0]+s[1]*s[1]+s[2]*s[2]);done.add(JannatiTerrainVertex(x:verts[i].x,y:verts[i].y,z:verts[i].z,normalX:len>1e-12?s[0]/len:0,normalY:len>1e-12?s[1]/len:1,normalZ:len>1e-12?s[2]/len:0,biome:verts[i].biome));}
    return JannatiTerrainMesh(vertices:List.unmodifiable(done),triangles:List.unmodifiable(faces));
  }
  bool containsPoint(double x,double z){if(!x.isFinite||!z.isFinite)return false;var inside=false;for(var i=0,j=boundary.length-1;i<boundary.length;j=i++){final a=boundary[j],b=boundary[i];if((a[1]>z)!=(b[1]>z)){final cx=a[0]+(b[0]-a[0])*(z-a[1])/(b[1]-a[1]);if(x<cx)inside=!inside;}final cross=_cross(a[0],a[1],b[0],b[1],x,z),dot=(x-a[0])*(x-b[0])+(z-a[1])*(z-b[1]);if(cross.abs()<1e-6&&dot<=1e-6)return true;}return inside;}
  String _cellKey(int x,int z)=>'$x:$z';
  Map<String,List<int>> _buildTriangleLookup(){
    final cells=<String,List<int>>{};
    for(var i=0;i<mesh.triangles.length;i++){
      final f=mesh.triangles[i],a=mesh.vertices[f.a],b=mesh.vertices[f.b],c=mesh.vertices[f.c];
      final minX=math.min(a.x,math.min(b.x,c.x)),maxX=math.max(a.x,math.max(b.x,c.x));
      final minZ=math.min(a.z,math.min(b.z,c.z)),maxZ=math.max(a.z,math.max(b.z,c.z));
      final x0=(minX/lookupCellSize).floor(),x1=(maxX/lookupCellSize).floor(),z0=(minZ/lookupCellSize).floor(),z1=(maxZ/lookupCellSize).floor();
      for(var x=x0;x<=x1;x++){for(var z=z0;z<=z1;z++){(cells[_cellKey(x,z)]??= <int>[]).add(i);}}
    }
    return Map.unmodifiable(cells.map((key,value)=>MapEntry(key,List<int>.unmodifiable(value))));
  }
  /// Fast height-only query against the exact generated mesh. The spatial
  /// triangle index is already a containment test, so no polygon edge scan or
  /// biome classification is needed for alignment-only callers.
  double? heightOnMeshAt(double x,double z){
    if(!x.isFinite||!z.isFinite)return null;
    final candidates=_triangleLookup[_cellKey((x/lookupCellSize).floor(),(z/lookupCellSize).floor())];
    if(candidates==null)return null;
    for(final index in candidates){final f=mesh.triangles[index],a=mesh.vertices[f.a],b=mesh.vertices[f.b],c=mesh.vertices[f.c],den=(b.z-c.z)*(a.x-c.x)+(c.x-b.x)*(a.z-c.z);
      if(den.abs()<1e-12)continue;
      final wa=((b.z-c.z)*(x-c.x)+(c.x-b.x)*(z-c.z))/den,wb=((c.z-a.z)*(x-c.x)+(a.x-c.x)*(z-c.z))/den,wc=1-wa-wb;
      if(wa< -1e-7||wb< -1e-7||wc< -1e-7)continue;
      return wa*a.y+wb*b.y+wc*c.y;
    }
    return null;
  }
  /// Spatially indexed barycentric sampling of the exact generated triangles.
  JannatiTerrainSample? sampleAt(double x,double z){
    if(!x.isFinite||!z.isFinite)return null;
    final candidates=_triangleLookup[_cellKey((x/lookupCellSize).floor(),(z/lookupCellSize).floor())];
    if(candidates==null)return null;
    for(final index in candidates){final f=mesh.triangles[index],a=mesh.vertices[f.a],b=mesh.vertices[f.b],c=mesh.vertices[f.c],den=(b.z-c.z)*(a.x-c.x)+(c.x-b.x)*(a.z-c.z);
      if(den.abs()<1e-12)continue;
      final wa=((b.z-c.z)*(x-c.x)+(c.x-b.x)*(z-c.z))/den,wb=((c.z-a.z)*(x-c.x)+(a.x-c.x)*(z-c.z))/den,wc=1-wa-wb;
      if(wa< -1e-7||wb< -1e-7||wc< -1e-7)continue;
      final nx=wa*a.normalX+wb*b.normalX+wc*c.normalX,ny=wa*a.normalY+wb*b.normalY+wc*c.normalY,nz=wa*a.normalZ+wb*b.normalZ+wc*c.normalZ,len=math.sqrt(nx*nx+ny*ny+nz*nz);
      return JannatiTerrainSample(height:wa*a.y+wb*b.y+wc*c.y,normalX:len>1e-12?nx/len:0,normalY:len>1e-12?ny/len:1,normalZ:len>1e-12?nz/len:0,biome:biomeAt(x,z));
    }
    return null;
  }
  double get minimumHeight=>mesh.vertices.map((v)=>v.y).reduce(math.min);
  double get maximumHeight=>mesh.vertices.map((v)=>v.y).reduce(math.max);
}