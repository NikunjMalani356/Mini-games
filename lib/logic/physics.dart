import 'dart:math';
import 'dart:typed_data';

/// A small physics engine: round and convex bodies, contacts with friction,
/// hinges and sprung wheels. y points down, units are meters and seconds.
/// It solves speeds with sequential impulses, which are kept from step to step.

typedef P = (double, double);

int _ids = 0;

class Shape {
  Shape.circle(this.cx, this.cy, this.r, {this.fragile = false}) : pts = const [] {
    _init();
  }

  /// A convex outline in any order of turning.
  Shape.poly(List<P> p, {this.fragile = false})
      : cx = 0,
        cy = 0,
        r = 0,
        pts = _turn(p) {
    _init();
  }

  Shape.box(double x, double y, double w, double h, {bool fragile = false})
      : this.poly([(x - w / 2, y - h / 2), (x + w / 2, y - h / 2), (x + w / 2, y + h / 2), (x - w / 2, y + h / 2)], fragile: fragile);

  static List<P> _turn(List<P> p) {
    var a = 0.0;
    for (var i = 0; i < p.length; i++) {
      final (x, y) = p[i];
      final (u, v) = p[(i + 1) % p.length];
      a += x * v - y * u;
    }
    return a >= 0 ? p : p.reversed.toList();
  }

  final int id = ++_ids;
  final double cx, cy, r;
  final List<P> pts;

  /// The vehicle breaks when this part hits something.
  final bool fragile;

  bool get round => pts.isEmpty;
  int get n => pts.length;

  /// Directions of the ground before and after this piece, so that a wheel
  /// rolls over the joint without a bump.
  P? before, after;

  // World position, refreshed every step.
  double wx = 0, wy = 0, minX = 0, minY = 0, maxX = 0, maxY = 0;
  late final Float64List vx, vy, nx, ny;

  void _init() {
    vx = Float64List(n);
    vy = Float64List(n);
    nx = Float64List(n);
    ny = Float64List(n);
  }

  void place(double x, double y, double c, double s) {
    if (round) {
      wx = x + cx * c - cy * s;
      wy = y + cx * s + cy * c;
      minX = wx - r;
      maxX = wx + r;
      minY = wy - r;
      maxY = wy + r;
      return;
    }
    minX = minY = 1e18;
    maxX = maxY = -1e18;
    for (var i = 0; i < n; i++) {
      final (px, py) = pts[i];
      final u = vx[i] = x + px * c - py * s, v = vy[i] = y + px * s + py * c;
      if (u < minX) minX = u;
      if (u > maxX) maxX = u;
      if (v < minY) minY = v;
      if (v > maxY) maxY = v;
    }
    for (var i = 0; i < n; i++) {
      final j = i + 1 == n ? 0 : i + 1, ex = vx[j] - vx[i], ey = vy[j] - vy[i], l = sqrt(ex * ex + ey * ey);
      nx[i] = ey / l;
      ny[i] = -ex / l;
    }
  }

  double get area {
    if (round) return pi * r * r;
    var a = 0.0;
    for (var i = 0; i < n; i++) {
      final (x, y) = pts[i];
      final (u, v) = pts[(i + 1) % n];
      a += x * v - y * u;
    }
    return a / 2;
  }
}

class Body {
  Body(this.x, this.y, this.shapes, {double density = 1, this.a = 0, this.mu = .8, this.bounce = 0, this.group = 0, this.look, bool fixed = false}) {
    if (!fixed) {
      var m = 0.0, i = 0.0;
      for (final s in shapes) {
        final sm = s.area * density;
        m += sm;
        if (s.round) {
          i += sm * (s.r * s.r / 2 + s.cx * s.cx + s.cy * s.cy);
        } else {
          var t = 0.0, b = 0.0;
          for (var k = 0; k < s.n; k++) {
            final (x0, y0) = s.pts[k];
            final (x1, y1) = s.pts[(k + 1) % s.n];
            final c = x0 * y1 - y0 * x1;
            t += c * (x0 * x0 + x0 * x1 + x1 * x1 + y0 * y0 + y0 * y1 + y1 * y1);
            b += c;
          }
          i += sm * t / (6 * b);
        }
      }
      mass = m;
      im = 1 / m;
      ii = 1 / i;
    }
    refresh();
  }

  double x, y, a;
  final List<Shape> shapes;
  double mu, bounce;
  double vx = 0, vy = 0, w = 0, mass = 0, im = 0, ii = 0;

  /// Speed of the surface, for a conveyor.
  double belt = 0;

  /// Bodies of the same group (not 0) pass through each other.
  final int group;

  /// What it looks like; only the drawing knows.
  final Object? look;
  double pull = 1; // Share of gravity.
  bool gone = false;
  bool touched = false;
  double minX = 0, minY = 0, maxX = 0, maxY = 0;

  bool get still => im == 0 && ii == 0;

  void refresh() {
    final c = cos(a), s = sin(a);
    minX = minY = 1e18;
    maxX = maxY = -1e18;
    for (final h in shapes) {
      h.place(x, y, c, s);
      minX = min(minX, h.minX);
      minY = min(minY, h.minY);
      maxX = max(maxX, h.maxX);
      maxY = max(maxY, h.maxY);
    }
  }

  P at(double px, double py) {
    final c = cos(a), s = sin(a);
    return (x + px * c - py * s, y + px * s + py * c);
  }

  void push(double jx, double jy, double rx, double ry) {
    vx += jx * im;
    vy += jy * im;
    w += (rx * jy - ry * jx) * ii;
  }
}

class _Point {
  double x = 0, y = 0, depth = 0, pn = 0, pt = 0;
  double rax = 0, ray = 0, rbx = 0, rby = 0, mn = 0, mt = 0, bias = 0;
  int key = 0;
}

class Contact {
  Contact(this.a, this.b, this.sa, this.sb);
  final Body a, b;
  final Shape sa, sb;
  double nx = 0, ny = 0, mu = 0; // From a to b.
  final pts = [_Point(), _Point()];
  int count = 0, seen = 0;

  /// How hard the two press on each other.
  double get force => (count > 0 ? pts[0].pn : 0) + (count > 1 ? pts[1].pn : 0);
}

abstract class Joint {
  void prepare(double dt);
  void solve();
}

/// A hinge. Optionally with a motor or an angle limit.
class Hinge extends Joint {
  Hinge(this.a, this.b, double x, double y, {this.lo, this.hi, this.speed = 0, this.torque = 0}) {
    final (ax, ay) = _local(a, x, y);
    final (bx, by) = _local(b, x, y);
    _ax = ax;
    _ay = ay;
    _bx = bx;
    _by = by;
    _ref = b.a - a.a;
  }
  final Body a, b;
  final double? lo, hi;
  double speed, torque;
  late final double _ax, _ay, _bx, _by, _ref;
  double _px = 0, _py = 0, _pm = 0, _pl = 0;
  double _rax = 0, _ray = 0, _rbx = 0, _rby = 0, _k11 = 0, _k12 = 0, _k22 = 0, _bx2 = 0, _by2 = 0, _mm = 0, _dt = 0, _lim = 0;
  int _side = 0;

  static (double, double) _local(Body b, double x, double y) {
    final c = cos(b.a), s = sin(b.a), dx = x - b.x, dy = y - b.y;
    return (dx * c + dy * s, -dx * s + dy * c);
  }

  P get point => a.at(_ax, _ay);

  @override
  void prepare(double dt) {
    _dt = dt;
    final ca = cos(a.a), sa = sin(a.a), cb = cos(b.a), sb = sin(b.a);
    _rax = _ax * ca - _ay * sa;
    _ray = _ax * sa + _ay * ca;
    _rbx = _bx * cb - _by * sb;
    _rby = _bx * sb + _by * cb;
    final m = a.im + b.im;
    final k11 = m + a.ii * _ray * _ray + b.ii * _rby * _rby;
    final k12 = -a.ii * _rax * _ray - b.ii * _rbx * _rby;
    final k22 = m + a.ii * _rax * _rax + b.ii * _rbx * _rbx;
    final d = 1 / (k11 * k22 - k12 * k12);
    _k11 = k22 * d;
    _k12 = -k12 * d;
    _k22 = k11 * d;
    _bx2 = -.25 / dt * (b.x + _rbx - a.x - _rax);
    _by2 = -.25 / dt * (b.y + _rby - a.y - _ray);
    final i = a.ii + b.ii;
    _mm = i > 0 ? 1 / i : 0;
    final ang = b.a - a.a - _ref;
    final side = lo != null && ang <= lo! ? -1 : (hi != null && ang >= hi! ? 1 : 0);
    if (side != _side) _pl = 0;
    _side = side;
    _lim = side == 0 ? 0 : .2 / dt * (ang - (side < 0 ? lo! : hi!));
    a.push(-_px, -_py, _rax, _ray);
    b.push(_px, _py, _rbx, _rby);
    a.w -= (_pm + _pl) * a.ii;
    b.w += (_pm + _pl) * b.ii;
  }

  @override
  void solve() {
    if (torque > 0) {
      final was = _pm, most = torque * _dt;
      _pm = (_pm - _mm * (b.w - a.w - speed)).clamp(-most, most);
      a.w -= (_pm - was) * a.ii;
      b.w += (_pm - was) * b.ii;
    }
    if (_side != 0) {
      final was = _pl, j = -_mm * (b.w - a.w + _lim);
      _pl = _side < 0 ? max(0, _pl + j) : min(0, _pl + j);
      a.w -= (_pl - was) * a.ii;
      b.w += (_pl - was) * b.ii;
    }
    final dx = _bx2 - (b.vx - b.w * _rby - a.vx + a.w * _ray), dy = _by2 - (b.vy + b.w * _rbx - a.vy - a.w * _rax);
    final jx = _k11 * dx + _k12 * dy, jy = _k12 * dx + _k22 * dy;
    _px += jx;
    _py += jy;
    a.push(-jx, -jy, _rax, _ray);
    b.push(jx, jy, _rbx, _rby);
  }
}

/// A wheel [b] on a spring under the body [a], with a motor.
class Axle extends Joint {
  Axle(this.a, this.b, {this.hertz = 4, this.damping = .7}) {
    final (x, y) = Hinge._local(a, b.x, b.y);
    _ax = x;
    _ay = y;
  }
  final Body a, b;
  final double hertz, damping;
  double speed = 0, torque = 0;
  late final double _ax, _ay;
  double _p = 0, _ps = 0, _pm = 0, _dt = 0;
  double _nx = 0, _ny = 0, _ux = 0, _uy = 0, _san = 0, _sbn = 0, _sau = 0, _sbu = 0, _mn = 0, _ms = 0, _mm = 0, _bias = 0, _gamma = 0, _bn = 0;

  @override
  void prepare(double dt) {
    _dt = dt;
    final c = cos(a.a), s = sin(a.a);
    final rx = _ax * c - _ay * s, ry = _ax * s + _ay * c;
    final dx = b.x - a.x - rx, dy = b.y - a.y - ry;
    // u runs along the spring (up and down in the vehicle), n across it.
    _ux = -s;
    _uy = c;
    _nx = c;
    _ny = s;
    _san = (dx + rx) * _ny - (dy + ry) * _nx;
    _sbn = 0;
    _sau = (dx + rx) * _uy - (dy + ry) * _ux;
    _sbu = 0;
    final m = a.im + b.im;
    _mn = 1 / (m + a.ii * _san * _san);
    _bn = .2 / dt * (dx * _nx + dy * _ny);
    final im = m + a.ii * _sau * _sau, mass = 1 / im;
    final off = dx * _ux + dy * _uy, om = 2 * pi * hertz, d = 2 * mass * damping * om;
    // Stiffer near the end of its way.
    final k = mass * om * om * (off.abs() > .16 ? 1 + (off.abs() - .16) * 40 : 1);
    _gamma = 1 / (dt * (d + dt * k));
    _bias = off * dt * k * _gamma;
    _ms = 1 / (im + _gamma);
    _mm = 1 / (a.ii + b.ii);
    _pm = _pm.clamp(-torque * dt, torque * dt);
    final px = _p * _nx + _ps * _ux, py = _p * _ny + _ps * _uy;
    a.vx -= px * a.im;
    a.vy -= py * a.im;
    a.w -= (_p * _san + _ps * _sau + _pm) * a.ii;
    b.vx += px * b.im;
    b.vy += py * b.im;
    b.w += _pm * b.ii;
  }

  @override
  void solve() {
    var c = _ux * (b.vx - a.vx) + _uy * (b.vy - a.vy) + _sbu * b.w - _sau * a.w;
    var j = -_ms * (c + _bias + _gamma * _ps);
    _ps += j;
    _add(j, _ux, _uy, _sau);
    final was = _pm, most = torque * _dt;
    _pm = (_pm - _mm * (b.w - a.w - speed)).clamp(-most, most);
    a.w -= (_pm - was) * a.ii;
    b.w += (_pm - was) * b.ii;
    c = _nx * (b.vx - a.vx) + _ny * (b.vy - a.vy) + _sbn * b.w - _san * a.w;
    j = -_mn * (c + _bn);
    _p += j;
    _add(j, _nx, _ny, _san);
  }

  void _add(double j, double x, double y, double sa) {
    a.vx -= j * x * a.im;
    a.vy -= j * y * a.im;
    a.w -= j * sa * a.ii;
    b.vx += j * x * b.im;
    b.vy += j * y * b.im;
  }
}

class World {
  double gravity = 16;
  final bodies = <Body>[];
  final joints = <Joint>[];
  final _contacts = <int, Contact>{};
  List<Contact> contacts = const [];
  int _stamp = 0;

  T add<T extends Object>(T o) {
    if (o is Body) bodies.add(o);
    if (o is Joint) joints.add(o);
    return o;
  }

  void drop(Body b) {
    b.gone = true;
    bodies.remove(b);
    joints.removeWhere((j) => (j is Hinge && (j.a == b || j.b == b)) || (j is Axle && (j.a == b || j.b == b)));
    _contacts.removeWhere((_, c) => c.a == b || c.b == b);
  }

  void step(double dt) {
    _stamp++;
    // Who is near whom?
    bodies.sort((p, q) => p.minX.compareTo(q.minX));
    final list = <Contact>[];
    for (var i = 0; i < bodies.length; i++) {
      final p = bodies[i];
      for (var j = i + 1; j < bodies.length; j++) {
        final q = bodies[j];
        if (q.minX > p.maxX) break;
        if (p.im == 0 && q.im == 0 && p.ii == 0 && q.ii == 0) continue;
        if (p.minY > q.maxY || q.minY > p.maxY || (p.group != 0 && p.group == q.group)) continue;
        for (final s in p.shapes) {
          for (final t in q.shapes) {
            if (s.minX > t.maxX || t.minX > s.maxX || s.minY > t.maxY || t.minY > s.maxY) continue;
            s.id < t.id ? _meet(p, q, s, t, list) : _meet(q, p, t, s, list);
          }
        }
      }
    }
    _contacts.removeWhere((_, c) => c.seen != _stamp);
    contacts = list;
    for (final b in bodies) if (b.im > 0) b.vy += gravity * b.pull * dt;
    for (final c in list) _prepare(c, dt);
    for (final j in joints) j.prepare(dt);
    for (var k = 0; k < 10; k++) {
      for (final j in joints) j.solve();
      for (final c in list) _solve(c);
    }
    for (final b in bodies) {
      if (b.vx == 0 && b.vy == 0 && b.w == 0) continue;
      b.x += b.vx * dt;
      b.y += b.vy * dt;
      b.a += b.w * dt;
      b.refresh();
    }
  }

  // Scratch for the contact that is being found.
  int _cn = 0;
  double _cnx = 0, _cny = 0;
  final _hx = Float64List(2), _hy = Float64List(2), _hd = Float64List(2);
  final _hk = Int32List(2);

  void _meet(Body a, Body b, Shape s, Shape t, List<Contact> out) {
    _cn = 0;
    if (s.round && t.round) {
      _balls(s, t);
    } else if (s.round) {
      _ballPoly(t, s);
      _cnx = -_cnx;
      _cny = -_cny;
    } else if (t.round) {
      _ballPoly(s, t);
    } else {
      _polys(s, t);
    }
    if (_cn == 0) return;
    final key = s.id * 1048576 + t.id;
    final c = _contacts[key] ??= Contact(a, b, s, t);
    c.seen = _stamp;
    // Impulses of the last step are a good start for this one.
    final p0 = c.pts[0], p1 = c.pts[1];
    final k0 = p0.key, n0 = p0.pn, t0 = p0.pt, k1 = p1.key, n1 = p1.pn, t1 = p1.pt, was = c.count;
    for (var i = 0; i < _cn; i++) {
      final p = c.pts[i];
      p.x = _hx[i];
      p.y = _hy[i];
      p.depth = _hd[i];
      p.key = _hk[i];
      p.pn = p.pt = 0;
      if (was > 0 && k0 == p.key) {
        p.pn = n0;
        p.pt = t0;
      } else if (was > 1 && k1 == p.key) {
        p.pn = n1;
        p.pt = t1;
      }
    }
    c.count = _cn;
    c.nx = _cnx;
    c.ny = _cny;
    c.mu = sqrt(a.mu * b.mu);
    a.touched = b.touched = true;
    out.add(c);
  }

  void _balls(Shape s, Shape t) {
    final dx = t.wx - s.wx, dy = t.wy - s.wy, d2 = dx * dx + dy * dy, r = s.r + t.r;
    if (d2 > r * r) return;
    final d = sqrt(d2);
    _cnx = d > 1e-6 ? dx / d : 0;
    _cny = d > 1e-6 ? dy / d : 1;
    _cn = 1;
    _hx[0] = s.wx + _cnx * s.r;
    _hy[0] = s.wy + _cny * s.r;
    _hd[0] = r - d;
    _hk[0] = 0;
  }

  void _ballPoly(Shape p, Shape c) {
    var best = -1e18, e = 0;
    for (var i = 0; i < p.n; i++) {
      final d = (c.wx - p.vx[i]) * p.nx[i] + (c.wy - p.vy[i]) * p.ny[i];
      if (d > c.r) return;
      if (d > best) {
        best = d;
        e = i;
      }
    }
    final f = e + 1 == p.n ? 0 : e + 1;
    final ax = p.vx[e], ay = p.vy[e], bx = p.vx[f], by = p.vy[f];
    final u = (c.wx - ax) * (bx - ax) + (c.wy - ay) * (by - ay), v = (c.wx - bx) * (ax - bx) + (c.wy - by) * (ay - by);
    _cn = 1;
    _hk[0] = e;
    if (best > 1e-9 && (u <= 0 || v <= 0)) {
      final qx = u <= 0 ? ax : bx, qy = u <= 0 ? ay : by;
      final dx = c.wx - qx, dy = c.wy - qy, d = sqrt(dx * dx + dy * dy);
      if (d > c.r) {
        _cn = 0;
        return;
      }
      // The next piece of ground takes over from here.
      final go = e == 0 ? (u <= 0 ? p.before : p.after) : (f == 0 && v <= 0 ? p.before : (e == 1 && u <= 0 ? p.after : null));
      if (go != null && dx * go.$1 + dy * go.$2 > 0) {
        _cn = 0;
        return;
      }
      _cnx = dx / d;
      _cny = dy / d;
      _hx[0] = qx;
      _hy[0] = qy;
      _hd[0] = c.r - d;
      return;
    }
    _cnx = p.nx[e];
    _cny = p.ny[e];
    _hx[0] = c.wx - _cnx * c.r;
    _hy[0] = c.wy - _cny * c.r;
    _hd[0] = c.r - best;
  }

  static (double, int) _gap(Shape s, Shape t) {
    var best = -1e18, at = 0;
    for (var i = 0; i < s.n; i++) {
      var low = 1e18;
      for (var j = 0; j < t.n; j++) {
        final d = (t.vx[j] - s.vx[i]) * s.nx[i] + (t.vy[j] - s.vy[i]) * s.ny[i];
        if (d < low) low = d;
      }
      if (low > best) {
        best = low;
        at = i;
        if (best > 0) break;
      }
    }
    return (best, at);
  }

  void _polys(Shape s, Shape t) {
    final (ga, ea) = _gap(s, t);
    if (ga > 0) return;
    final (gb, eb) = _gap(t, s);
    if (gb > 0) return;
    final flip = gb > ga * .98 + .002;
    final r = flip ? t : s, q = flip ? s : t, e = flip ? eb : ea;
    final nx = r.nx[e], ny = r.ny[e];
    // The side of the other shape that faces this one.
    var k = 0, low = 1e18;
    for (var i = 0; i < q.n; i++) {
      final d = q.nx[i] * nx + q.ny[i] * ny;
      if (d < low) {
        low = d;
        k = i;
      }
    }
    final k2 = k + 1 == q.n ? 0 : k + 1, f = e + 1 == r.n ? 0 : e + 1;
    var x0 = q.vx[k], y0 = q.vy[k], x1 = q.vx[k2], y1 = q.vy[k2];
    var i0 = k, i1 = k2;
    final tx = -ny, ty = nx; // Along the side, from e to f.
    final lo = r.vx[e] * tx + r.vy[e] * ty, hi = r.vx[f] * tx + r.vy[f] * ty;
    var d0 = x0 * tx + y0 * ty, d1 = x1 * tx + y1 * ty;
    if ((d0 < lo && d1 < lo) || (d0 > hi && d1 > hi)) return;
    void cut(double edge, bool upper, int mark) {
      final out0 = upper ? d0 > edge : d0 < edge, out1 = upper ? d1 > edge : d1 < edge;
      if (!out0 && !out1) return;
      final u = (edge - d0) / (d1 - d0), x = x0 + (x1 - x0) * u, y = y0 + (y1 - y0) * u;
      if (out0) {
        x0 = x;
        y0 = y;
        d0 = edge;
        i0 = mark;
      } else {
        x1 = x;
        y1 = y;
        d1 = edge;
        i1 = mark;
      }
    }

    cut(lo, false, 20 + e);
    cut(hi, true, 40 + e);
    void take(double x, double y, int id) {
      final d = (x - r.vx[e]) * nx + (y - r.vy[e]) * ny;
      if (d > 0) return;
      _hx[_cn] = x;
      _hy[_cn] = y;
      _hd[_cn] = -d;
      _hk[_cn] = id * 100 + e * 2 + (flip ? 1 : 0);
      _cn++;
    }

    take(x0, y0, i0);
    take(x1, y1, i1);
    _cnx = flip ? -nx : nx;
    _cny = flip ? -ny : ny;
  }

  void _prepare(Contact c, double dt) {
    final a = c.a, b = c.b, nx = c.nx, ny = c.ny, tx = -ny, ty = nx;
    for (var i = 0; i < c.count; i++) {
      final p = c.pts[i];
      p.rax = p.x - a.x;
      p.ray = p.y - a.y;
      p.rbx = p.x - b.x;
      p.rby = p.y - b.y;
      final an = p.rax * ny - p.ray * nx, bn = p.rbx * ny - p.rby * nx, at = p.rax * ty - p.ray * tx, bt = p.rbx * ty - p.rby * tx;
      p.mn = 1 / (a.im + b.im + a.ii * an * an + b.ii * bn * bn);
      p.mt = 1 / (a.im + b.im + a.ii * at * at + b.ii * bt * bt);
      p.bias = min(3.5, .2 / dt * max(0, p.depth - .006));
      final e = max(a.bounce, b.bounce);
      if (e > 0) {
        final v = (b.vx - b.w * p.rby - a.vx + a.w * p.ray) * nx + (b.vy + b.w * p.rbx - a.vy - a.w * p.rax) * ny;
        if (v < -1) p.bias = max(p.bias, -e * v);
      }
      final jx = p.pn * nx + p.pt * tx, jy = p.pn * ny + p.pt * ty;
      a.push(-jx, -jy, p.rax, p.ray);
      b.push(jx, jy, p.rbx, p.rby);
    }
  }

  void _solve(Contact c) {
    final a = c.a, b = c.b, nx = c.nx, ny = c.ny, tx = -ny, ty = nx;
    // t points to the left on top of a; the belt moves things to the right.
    final belt = a.belt != 0 ? -a.belt : (b.belt != 0 ? -b.belt : 0.0);
    for (var i = 0; i < c.count; i++) {
      final p = c.pts[i];
      var dx = b.vx - b.w * p.rby - a.vx + a.w * p.ray, dy = b.vy + b.w * p.rbx - a.vy - a.w * p.rax;
      final most = c.mu * p.pn, was = p.pt;
      p.pt = (was - p.mt * (dx * tx + dy * ty + belt)).clamp(-most, most);
      final jt = p.pt - was;
      a.push(-jt * tx, -jt * ty, p.rax, p.ray);
      b.push(jt * tx, jt * ty, p.rbx, p.rby);
      dx = b.vx - b.w * p.rby - a.vx + a.w * p.ray;
      dy = b.vy + b.w * p.rbx - a.vy - a.w * p.rax;
      final wn = p.pn;
      p.pn = max(0, wn - p.mn * (dx * nx + dy * ny - p.bias));
      final jn = p.pn - wn;
      a.push(-jn * nx, -jn * ny, p.rax, p.ray);
      b.push(jn * nx, jn * ny, p.rbx, p.rby);
    }
  }
}
