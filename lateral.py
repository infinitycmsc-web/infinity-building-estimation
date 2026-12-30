# -*- coding: utf-8 -*-
"""Seismic (ECP 201 equivalent static) and wind (ECP 201) on the parsed model.
Every coefficient is a named parameter so the engineer can override it; nothing here
is presented as the final design."""
import math

# --- ECP 201 parameters, all editable -------------------------------------
SEISMIC = dict(
    zone=3,                 # 1..5, Egypt; zone 3 = A = 0.15g (Cairo region default)
    A={1: 0.05, 2: 0.10, 3: 0.15, 4: 0.20, 5: 0.25},
    soil='C',               # A rocky, B stiff, C medium, D soft
    S={'A': 1.0, 'B': 1.2, 'C': 1.5, 'D': 1.8},
    gamma_I=1.0,            # importance factor, residential
    R=5.0,                  # behaviour factor, moment frames + walls
    gamma_p=1.0,            # plan irregularity factor
)
WIND = dict(
    Vb=31.0,                # m/s basic design wind speed (Egypt, open country)
    rho=1.225,              # kg/m3
    terrain='B',            # exposure category
    Cp_windward=0.8, Cp_leeward=-0.4,
    gamma=1.3,              # load factor on wind in the combinations
)

def period_T(H, Ct=0.075, alpha=0.75):
    """Fundamental period, T = Ct * H^0.75 (ECP 201 / typical RC)."""
    return Ct * H**alpha

def seismic_base_shear(W_total, H, floors, p=None, storey=3.0, seismic_on=None):
    p = {**SEISMIC, **(p or {})}
    T = period_T(H)
    A = p['A'][p['zone']]; S = p['S'][p['soil']]
    # ECP 201 static: V = (A * S * gamma_I / (R * gamma_p)) * W, with the plateau on Sd(T)
    V = (A * S * p['gamma_I']) / (p['R'] * p['gamma_p']) * W_total
    # the equivalent static method is only valid inside the code's limits
    limits = dict(T_limit=2.0, H_limit=60.0, floors_rule=9)
    allowed = T <= limits['T_limit'] and H <= limits['H_limit']
    reason = []
    if T > limits['T_limit']: reason.append(f'T = {T:.2f} s exceeds {limits["T_limit"]} s')
    if H > limits['H_limit']: reason.append(f'H = {H:.1f} m exceeds {limits["H_limit"]} m')
    if not allowed: reason.append('dynamic (response spectrum) analysis required')
    if floors > limits['floors_rule']:
        reason.append(f'{floors} floors is above the 9-floor rule the engineer set: seismic enters automatically')
    return dict(T=round(T,3), A=A, S=S, V=round(V,1), W=round(W_total,1),
                allowed=allowed, notes=reason, limits=limits,
                method='ECP 201 equivalent static, V = A*S*gamma_I/(R*gamma_p) * W')

def distribute(V, floors, storey=3.0):
    """Lateral force at each floor, triangular: Fi = V * Wi*Hi / sum(Wj*Hj)."""
    Ws = [1.0 for _ in range(floors)]           # equal floor weights for now
    Hs = [(i+1)*storey for i in range(floors)]
    denom = sum(w*h for w, h in zip(Ws, Hs))
    return [dict(floor=i+1, H=Hs[i], F=round(V*Ws[i]*Hs[i]/denom, 1)) for i in range(floors)]

def wind_pressure(H, p=None):
    p = {**WIND, **(p or {})}
    q = 0.5 * p['rho'] * p['Vb']**2 / 1000.0     # kN/m2
    Ce = 1.0 + 0.05 * H                          # crude exposure/height factor, stated
    return dict(q0=round(q,3), Ce=round(Ce,3), q=round(q*Ce,3),
                p_windward=round(q*Ce*p['Cp_windward'],3),
                p_leeward=round(q*Ce*p['Cp_leeward'],3),
                net=round(q*Ce*(p['Cp_windward']+abs(p['Cp_leeward'])),3),
                method='q = 0.5*rho*Vb^2, Ce height factor (linear, stated), p = Ce*q*Cp')

def lateral_cases(floors, H, W_total, p_seis=None, p_wind=None, seismic_on=None):
    """Which cases run, and why. Above 9 floors seismic enters automatically; at 9 or
    fewer it runs only when switched on. Wind always runs."""
    auto = floors > 9
    run_seismic = auto or bool(seismic_on)
    cases = []
    if run_seismic:
        s = seismic_base_shear(W_total, H, floors, p_seis)
        cases.append(dict(case='SEISMIC', why='automatic: above 9 floors' if auto else 'switched on by the engineer', **s))
    cases.append(dict(case='WIND', why='always', **wind_pressure(H, p_wind)))
    return dict(seismic_ran=run_seismic, auto=auto, cases=cases)

if __name__ == '__main__':
    for floors in (4, 9, 10, 12):
        H = floors*3.0
        r = lateral_cases(floors, H, 3000.0)
        s = next((c for c in r['cases'] if c['case']=='SEISMIC'), None)
        w = next(c for c in r['cases'] if c['case']=='WIND')
        print(f'floors {floors}: seismic {"ran" if s else "not run"}',
              f"V={s['V']} kN T={s['T']} s" if s else '', '| wind net', w['net'], 'kN/m2')
