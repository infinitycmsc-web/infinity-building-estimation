# -*- coding: utf-8 -*-
"""Lateral actions on the parsed model.

Seismic: ECP 201 (Egyptian Code for Loads, 2012 edition) equivalent static method.
  F_b = gamma * lambda * S_d(T1) * W / g
  S_d(T) = S_e(T) / R, with the code's floor  S_d >= 0.2 * a_g * gamma
  S_e(T) = a_g * gamma * S * [1 + (T/T_B)(2.5*eta - 1)]     0 <= T <= T_B
         = 2.5 * a_g * gamma * S * eta                      T_B <= T <= T_C
         = 2.5 * a_g * gamma * S * eta * (T_C/T)             T_C <= T <= T_D
         = 2.5 * a_g * gamma * S * eta * (T_C*T_D/T^2)       T >= T_D
  T1 = C_t * H^0.75, C_t = 0.075 for a moment frame.
  lambda = 0.85 when T1 <= 2*T_C and the building has more than two storeys, else 1.0.
  Equivalent static is allowed only for a regular building with T1 <= 2 s (ECP also
  caps at 4*T_C); outside that the code asks for response spectrum analysis and this
  module says so instead of returning a static number.

Wind: ECP 201 basic wind, kept as a clearly labelled PLACEHOLDER - the height factor
below is linear, not the code's exposure table, so nothing may print it as a final
pressure on a sheet until the table is entered.

Published values used (confirm against the code before anything reaches a sheet):
  zone a_g: 1 = 0.10, 2 = 0.125, 3 = 0.15, 4 = 0.20, 5 = 0.25 (g)
    zone 2 = 0.125g is stated in a published ECP 201-2012 case study (Azhar CERM J.);
    zone 3 = 0.15g is the Greater Cairo value used throughout the literature.
  soil C: S = 1.5, T_B = 0.10 s, T_C = 0.25 s, T_D = 1.2 s (ECP 2008/2012 table,
    reproduced in published papers on ECP; the 2012 seismic chapter keeps it).
"""

G = 9.81

SEISMIC = dict(
    zone=3,
    a_g={1: 0.10, 2: 0.125, 3: 0.15, 4: 0.20, 5: 0.25},
    soil='C',
    soil_table={
        'A': dict(S=1.0, T_B=0.10, T_C=0.20, T_D=0.90),
        'B': dict(S=1.2, T_B=0.10, T_C=0.20, T_D=1.00),
        'C': dict(S=1.5, T_B=0.10, T_C=0.25, T_D=1.20),
        'D': dict(S=1.8, T_B=0.10, T_C=0.30, T_D=1.50),
    },
    eta=1.0,          # 5% damping
    R=5.0,            # behaviour factor
    gamma=1.0,        # importance factor
    gamma_p=1.0,      # plan irregularity factor
    Ct=0.075,
)

WIND = dict(
    Vb=31.0, rho=1.225, Cp_windward=0.8, Cp_leeward=-0.4, gamma=1.3,
    placeholder=True,          # Ce below is NOT the code exposure table
)

def period_T(H, Ct=None):
    return (Ct or SEISMIC['Ct']) * H ** 0.75

def spectral_accel(T, p=None, T1=None):
    """S_d(T) in units of g, plus the branch it came from and the substituted values."""
    p = {**SEISMIC, **(p or {})}
    a_g = p['a_g'][p['zone']]
    soil = p['soil_table'][p['soil']]
    S, TB, TC, TD = soil['S'], soil['T_B'], soil['T_C'], soil['T_D']
    plateau = 2.5 * a_g * p['gamma'] * S * p['eta']
    if T <= TB:
        Se = a_g * p['gamma'] * S * (1 + (T / TB) * (2.5 * p['eta'] - 1)); branch = 'T <= T_B (rising)'
    elif T <= TC:
        Se = plateau; branch = 'T_B <= T <= T_C (plateau 2.5 a_g S eta)'
    elif T <= TD:
        Se = plateau * (TC / T); branch = 'T_C <= T <= T_D (decaying T_C/T)'
    else:
        Se = plateau * (TC * TD / (T * T)); branch = 'T >= T_D (decaying 1/T^2)'
    Sd = Se / p['R']
    floor = 0.2 * a_g * p['gamma']
    bound = Sd < floor
    if bound:
        Sd = floor
    return dict(T=round(T, 3), branch=branch, S_e=round(Se, 4), S_d=round(Sd, 5),
                a_g=a_g, S=S, T_B=TB, T_C=TC, T_D=TD, eta=p['eta'], R=p['R'],
                gamma=p['gamma'], floor=round(floor, 4), at_floor=bound)

def seismic_base_shear(storey_weights, storey_height=3.0, p=None, floors=None):
    """storey_weights: kN per floor, bottom first. W is their sum."""
    p = {**SEISMIC, **(p or {})}
    W = sum(storey_weights)
    n = floors if floors is not None else len(storey_weights)
    H = n * storey_height
    T1 = period_T(H)
    spec = spectral_accel(T1, p)
    lam = 0.85 if (T1 <= 2 * spec['T_C'] and n > 2) else 1.0
    Fb = p['gamma'] * lam * spec['S_d'] * W          # S_d is in g, so S_d*W is already a force
    allowed = T1 <= 2.0
    notes = []
    if not allowed:
        notes.append(f'T1 = {T1:.2f} s exceeds the 2 s limit for equivalent static: '
                     'response spectrum analysis required')
    if n > 9:
        notes.append(f'{n} floors is above the 9-floor rule the engineer set: seismic enters automatically')
    else:
        notes.append(f'{n} floors: seismic enters only because it was switched on (9-floor rule)')
    return dict(T1=round(T1, 3), W=round(W, 1), H=H, n=n, lam=lam, F_b=round(Fb, 1),
                F_b_frac=round(Fb / W, 4), allowed=allowed, notes=notes, spectrum=spec,
                formula='F_b = gamma * lambda * S_d(T1) * W',
                substituted=(f"gamma={p['gamma']}, lambda={lam}, S_d(T1)={spec['S_d']}g "
                             f"(branch: {spec['branch']}, S={spec['S']}, a_g={spec['a_g']}g, "
                             f"T_C={spec['T_C']} s, R={spec['R']}), W={W:.0f} kN, "
                             f"T1={T1:.3f} s -> F_b={Fb:.0f} kN"))

def distribute(F_b, storey_weights, storey_height=3.0):
    """F_i = F_b * W_i*z_i / sum(W_j*z_j), with the real storey weights."""
    z = [(i + 1) * storey_height for i in range(len(storey_weights))]
    denom = sum(w * zi for w, zi in zip(storey_weights, z))
    return [dict(floor=i + 1, z=z[i], W=storey_weights[i],
                 F=round(F_b * storey_weights[i] * z[i] / denom, 1))
            for i in range(len(storey_weights))]

def wind_pressure(H, p=None):
    p = {**WIND, **(p or {})}
    q = 0.5 * p['rho'] * p['Vb'] ** 2 / 1000.0
    Ce = 1.0 + 0.05 * H                      # PLACEHOLDER, not the code exposure table
    return dict(q0=round(q, 3), Ce=round(Ce, 3), net=round(q * Ce * (p['Cp_windward'] + abs(p['Cp_leeward'])), 3),
                placeholder=True,
                note='Ce = 1 + 0.05H is a placeholder, not the ECP exposure table: '
                     'do not print this as a final wind pressure on a sheet')

def lateral_cases(storey_weights, storey_height=3.0, p_seis=None, p_wind=None, seismic_on=None):
    n = len(storey_weights)
    auto = n > 9
    cases = []
    if auto or seismic_on:
        s = seismic_base_shear(storey_weights, storey_height, p_seis)
        s['why'] = 'automatic: above 9 floors' if auto else 'switched on by the engineer'
        s['case'] = 'SEISMIC'
        cases.append(s)
    w = wind_pressure(n * storey_height, p_wind)
    w['why'] = 'always'
    w['case'] = 'WIND'
    cases.append(w)
    return dict(seismic_ran=auto or bool(seismic_on), auto=auto, cases=cases)

if __name__ == '__main__':
    for floors in (4, 9, 10, 12, 16):
        wts = [750.0] * floors
        r = lateral_cases(wts)
        s = next((c for c in r['cases'] if c['case'] == 'SEISMIC'), None)
        wind = next(c for c in r['cases'] if c['case'] == 'WIND')
        if s:
            print(f"{floors} fl: T1={s['T1']} s  F_b={s['F_b']} kN  ({100*s['F_b_frac']:.2f}% W)  "
                  f"branch={s['spectrum']['branch']}  at_floor={s['spectrum']['at_floor']}  wind_ph={wind['net']}")
        else:
            print(f"{floors} fl: seismic not run (9-floor rule)  wind_ph={wind['net']}")
    print()
    print(lateral_cases([750.0]*10)['cases'][0]['substituted'])
