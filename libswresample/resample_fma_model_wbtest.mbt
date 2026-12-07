let lcg_ref_b64 : Bytes =
  b"T4ZqPwi6lL6AegO7NyhjP2WfLb+VySC/HwWUvZL0N74AnkK+4tdqvwWxWL+7Gc4+M7tLP6CcAj/u" +
  b"0Aw/BU4Zv91G0T6BNnA/7voJPmquJ7/6Nc++1WN2P7hOUj+OzXo/UNR3Pz6tlL362wa/u/pXP6zb" +
  b"NL4qwKe/wBIku0A3yr0YO0y/urcBvoEMCr/q+Sq/ytsBP1zsST/35Ww/uPBwviNpQL+caU+/2wUJ" +
  b"P/TVBz9bOYg+54JcPzjk4b7nlXG/Nrkhv0/99T4HZNQ+5trLPU6nPT9cLzk/NnLEPdaEET8YGso9" +
  b"zpHgvpjaxD4RIgA+gCnjvlC6GL0uu04+TS5JvsJ0BL5La4C/MBODvTB6Aj9Bl+Q950AZPhKjg748" +
  b"ql8+5imHPRMFgb/rYea+D6MaP3bGN78wPps+3EdEvgZGLL/aCjO/G2KTvqKkAz7mVmq/KvhnPR0S" +
  b"RL+2Cma/3aWbPsj1HD9Xi7g+QP1TOx2KZT8QXUU+uBj8vcJzjj+kNk4+CAxBvBpTrT3l9X6/kaSC" +
  b"vxpzBr5onEQ/GD6NP4GjgD5Islm/s0LXvvIhzD1agDC/JK84v12eSb/SFR+/n+nsPjACuD2kdx8+" +
  b"QCrcPiLg3r7pLyu/ZDBHvsYXPT8MagY/0q7XvdpzIr8cFCm/FOc+Pxu/ND+9uFg/2SuSvqpoo7/O" +
  b"oZU+CXXMPoJrgD+Q1Z0+kBpZPOV5YD/ykR6/j7wevgiZ7L4tiKs+a5mRP+Btrz2JRlY/QB2PPjMk" +
  b"AT4lKMA+KG8FvVEBPD/VZT0/jMTgPsAS474G86Y+yoUCP0DBBL9vtCg/8tTCPrm2gr98UQu/YJXR" +
  b"PaQEVj5+SaM+uXGDPx5LEj/YnHy+cKfhu46qlb4dKhY/RSkEP+eyFL84oss9ZTyzPtZIv77Cp12/" +
  b"ZHgWvycXab8tzHy/vGOLPnDNobugDyO+ya/nvo+NN7/MpQ8/H37YPrfSQz7ZN9k+HmVSv7C+AL+s" +
  b"0SY/1sktPihMGr/CG6O/qkf9Pl4p2j1Z0Aq+BJ7SPr+6RL+I0xs/XAFIPxH5dz9frRM/MrVdv1o5" +
  b"yD5M8RC/F7CrPj7kj7523ae+9CauP77FoT4AqSU9FH9QvtJKqz7ytcG+JHs6v2PFQL7m6D4/rPhk" +
  b"P48owL7wM6O89Hx7PyiZbL7lip++AkgyPsYjWz7zejQ+VTFQvxXzAj/54SE/5GKfPnArD73gzgW+" +
  b"UJlkv1DGu75wo5M++u8aPpYjcD/FGwC/nxxXvn5DC79kom2/xsciv/5ypr5QVgy/fMcfv4yGxr4E" +
  b"ZIe/AU7Nvs2ELj8MKKU+96ukPpCCrz5YEZU8FGecPokhX78sPTS+jYHJvoMPKL/s25e+dbF/v5t9" +
  b"lL467DS/8EZVPLUAcD/pHQ0/ArbgPuCSeT9sWrU+rh9IP6Abljwm5cq+6H1aP92MgL6QBhe/xEsf" +
  b"v04cg77X+SQ/GozhvmofQ7+4PaI+3tdbvqEIo78GmtW98IefvdfXXb9AS3+/TqBQv5AmsD3WOla/" +
  b"yLoovSo7D7+73la/Titcv2heqb20IsA+p4m8vewks76/uGC/YtIhPqPTLL8XuA6/flgiPtSbzz4Y" +
  b"bkY/wDVEP38zSD5JhxA/2B39vtvzGb9wPTg/0FN1P8YIDT8a5HC/njaiPucpN79gGis+Gdw6PzlL" +
  b"ar4stTA/y9n9PmlIx70GJQk/gVlaP+3uPj/jZCA/k9t2vw4Xib3e6uW+tM9RvpA/ej0RCsW/JtYZ" +
  b"Plb9C76HKOy+p4BHPxiKIb6Z8sy+jnTivvWBST8sIuW8eMFIPigugr5guDY8CJ2mPfYXsL46Zog/" +
  b"KN9KPexIGz8mWuQ+AoxxvxOsgT7541s/SovuPuPOTz/uqW4/RpjUPk4lSb5/y3I+6IxfPH4Wsz6G" +
  b"N64+CE7+volFTj8hxxW/iTt3v8xbF78g/rQ95tfFP1B8H74dLFW/1h2EvfhZsb3ZrZG+1WBVvh2l" +
  b"ST+Y45M+AkiCvRHcPj/E08g+jDGdPR/pQr9AwKG+GGarP+v2Iz9gYoi+qZpgvVAnkT4h1UW9go6j" +
  b"PnqNZz9MS3C+sE26vhNLRz4QhdM+nOROPpHkYj7Mn4E/z0OdPsJb5T4skw4/ZEBIv2zPvL7dx2M/" +
  b"BEIjPjTycb9COmA+LiJ/P7YfAz8U00A8/rylPYBJXj/8CaM+5oVLP/i0ST/Uy6u9c035vmiRgb1G" +
  b"0GM/+HzBvQNjHL+wLLA+lqYlPyREAb/FxUO/W4xmPxO2AL/f12y+HOX8PdXVm7++l4S+ODiSvaTJ" +
  b"Fb8qPHQ/1mc1Pg92XL+3BiM/vs8av3DVIT68h6e9GwE0vlkV174g+OW+kr6ivjC6ur4JqZg/ULxY" +
  b"Py6L+T6lPf6+5B/rvjulPT9pCVM/3NYhv+RDG788zAY/PVgov5RghL16mZI+FLRtvyid37xydcc+" +
  b"gUhNP5kC1L7/K4S/wKkVPliNPD82rG++tBZEv4xvhz59OiI+TGrIvuyOJz+37lw/Hiq7vrBdsD0z" +
  b"yyo/qrkQP4gtPz9gAug+ZMBZveARoz5QoSY88J8wvkTfXD9Y+UA9xRZtv5xdqLz38gU/RZkRPy9t" +
  b"bz+Qiei9TIOwv9hO6z2UAEg/Avkhv20gLD4EXW0/Edl5PzSgJT9yW3C/qN7mPkknKj8lRyA/sNSY" +
  b"PEbxPz7UP+M+aAOuv96Ob76Disc+XByCPb/Esb7kLUG/BeYQPvUECz9baAG/ru4av6MjLD9uhDU/" +
  b"5ssHP3fFwT4QBnE+VtZSP+4+Qb9MxGO/w3BBP3pqlz4SnI0+0IkuPtw4Sb+EZee+IgZ7vlgm7b6C" +
  b"44y+3g2CPN9BuL4EfK68dipiP8Y/Jb9SRVq/SbFgvxgtcj7HpAw/EMk6v7JFRb77Ppu/foqWvhgA" +
  b"Oj9ug7e+mkk0Py4Zaj9kkWk/EDCpPLEL1b7gQ0k/EdMmvjqPQD5wfZs8rph7vhvpYz/804a+QeX3" +
  b"PnpucT98nUc/cKPnPTxJHD45M9g+FK9Ov9iONL9QvSi/YLJEv8k+ML/MrXq/G8r4vvbcsj1woaI+" +
  b"ys6MPjQMbT/AAm8+UmP+vo9yHL9uVXK/vXsov3vvOr/0Jbu9c+stP/zGcz8CfvO+0tBVvzbGK793" +
  b"I1S/kHAJP5nYuz6cTZU+3qLhPtQVAb9HR6i9cmoyvoryT74keSa+w9E1PYtJTL5Yso6+oLNUPuoX" +
  b"pb4cGZS/2L00v4SfYr1AtQM+nWowPyEPQz8TJhQ/Rwczv3AONb/26Bc/T+VjPnx8qD6hGVi+wNw/" +
  b"vZ62IT+CQyK/YwsDv/LCljy8Hvw+khSIvka0zr5lP1K/DQI7v8XO/L6MYnS+RDeJP5w6ZT6tvIC/" +
  b"O+EGvywCiz7TZ4Q+XdkwP2bzPj6Zumw+rMpyP3y6Wz6eGHq/hmPpPf5m7T45l4i+esOKPEDmIr+G" +
  b"cxw+NJU9v2JGMb98t4I/IPBivXQYbb/JMlO/qAq5Pk2WLj8+ZQS/fl6UPiujCD52mw0+UDM/P51M" +
  b"Nb8IMlI9BGuPP1twLb6SOW0/hjoavjp4xr5CPBs+gTgpvxhOVT82NxS/z/jovQgDSL9w4wC+1gwG" +
  b"P4TQbL5N6lK/HLkSvqDReD/V2VK/xv+APqEpST8WGzm/1OpwvvSp4b1wJHM9yMQEv4U0gT747+8+" +
  b"WTQsvxx5dL7Js4A+qUopPx8iYD8eYIY+erzrvsb8Kz9bMwK/P+iYvz19/L7YzEO/jNRCvq5v5T0C" +
  b"nhe/cvRnv1XiBL81Rfa+Xch4v7hzt74iKHU/Np2mvrcLhb9VZAM/oRJ7PzkIbz/RQME+CbYQPoWB" +
  b"Hr6guwe/oMK7PhINnL22dBQ/RHImP8ib3b5qDfA+YKx6P94doz67eEu/6HFIv/IGvb08vGG+Y7Uh" +
  b"P46+iT7polG/QOc7vwyzT7/LuQY/QL+QPM/AwL6p0Yg+xFUMvyjyrr6eCUS//tFNvgEPPz+Q2za/" +
  b"qOSIv2jRNj+uu0k+vG8kPpzqhL0NwW6/hFM1Pprmiz6wCwc9Uj5uvX3J7T59CgE/oaTvvi6fdT/p" +
  b"8yC/3N+2veMyrz76C0C+LLkCP/Y2mb5Uyn2+j+5rvxxm4D4W8ry8EeijvZFtFT/i8I2+Rh9jv9zm" +
  b"lr6m3tg9YGtBvJYswD6Shks/RKCaPv4w+76Ox2E+JtQxP3GQBj/Qa6C97hDNvuadCT+oQaW92Pae" +
  b"v4g3Cr/269q9qKWSu0tHtDylXbG+LtZNvlp5mz67zEc/eEmAPYYSob98J9U+ozbiPTqMmj6ADjE/" +
  b"H8Ycv6GfDj/ztYY+L0gUPzYgSb9vIO4+ekDzPulbN7/+SXC+GDojv0Mslj4tQbE+Ab25PobVi75l" +
  b"nRe/+JQKP3FdA79Vv6M+tN6MvQHzmL7uOk4/ovgBPoHsDT9wyWA8tCGgviYTpz6KrTy+HOT7PvKZ" +
  b"dT9j4Vs+Ab4PvxG49b4kxRQ/yI0Vvzjz5r2U6ks/SbVsv46gHj5VQKE+79Uwv0b0g75MTli/4O4q" +
  b"vYsOrT5YVU0+HCgxP4yBiD8TjpE+9UOxvrEGHj86Nbo+HITPPhkLyr4VDni/dFicPEf3Gr+UW2E+" +
  b"97lbP89S9z4Q6oM9Y+SOvpiUUD1EE0a/MOwZv0iVGL/7VUW/PBKxPbfLiz9iMMu++5MdvzFYTT9C" +
  b"7QS/yxWVvoMzsj0MhRy/xSrePEVBur5S9kg/0RyNP4DQijtKDSu+dp0cv0Fr2T7n4xE/HL4EP5o/" +
  b"Pz5WjBi/kTzzvZ6aNb9g2VM+Yf8Wvi9Zsb5hlgK/kM5/PdsfrD+SQbe+FL/IvRLngj+e6j0+HrUI" +
  b"P6qqRj3/iWu/el7WvkyMubznnUW/+uiqvqMVh77fbX4++37PPjHHxr4KXT29Y45Fviu8xL762BS/" +
  b"MlRKPuEnDT67ZQ+/UTVwPi5xMz/K7se+NoA1vwyncb8zcBK/TIOHP6M4RL2/Ox2+NOocP1DeT79Z" +
  b"1yg/nPanvaAAY7+fSV8+teDKvqLEy74Sb849MAb0PqA3Oz2xwmE/5Et6PyMvYb4Qg/0+SmYkv4AQ" +
  b"Lb0oAxk/dmJuv57QAr+hdw6/F04rv8dIWr9kLKe+q6J7P27/Zz4YByk+lOfKPoYjK7/3k7Y+iJhf" +
  b"P/Sdaz+GTam+RPrfvoRpFz9OgBm/Fw6/Pj3AJr+A+wc99tqSP0uXKb98ppG+PnbcPup+Jr/PgEO/" +
  b"34siP3Ujjz5K3Iu+ZUESP9Fw3r5QM9S+nJEJPhxPtb7gLvC+TCOevssqZr4CU7E+0HZ1PygEVr2C" +
  b"jNS+Uht5P6Mqgz8QH/w+B2g2PnaRWb9J0Cm/ov8dv5ZIPr+gRKM8IpEqv5CSkDzwXEo/EHyzvfL5" +
  b"pj6fgAa/jOUuvw2vZ77k8pe9yCIAP13D1L58gDy/C75Zv4C2mL0Wf4E+IgwNvsn2LT/wVGW/YB+j" +
  b"PNCjNj/bYqk+ygwqP3poaD/AATM8csOUvydA4D5eLSw/K7cNv0pEcr9Y3LG+0iVrP9brib4ALWc8" +
  b"yPkfP1iPgT8U7Ai+DYQVv0c7Rz/FW+O9H1n1PI9C270RgZI+e7E2P1gCcb3HgQU/RoA5vidZKL/7" +
  b"zKa+g5XkPhhRdz4eBkq/avWAvdxtwj66Ga88YxZEv+oHRT/wDOw9SJGuvrGZWj987bI+5rmqPTVQ" +
  b"Yz85fSU/6DFvPa2/RL5pIDe/6PUwPW7WEzw0fmS+TDCcPdXvpz+4ybe+ZB0Mv+B0lz068g6/u+ZO" +
  b"PtoLYr8OBiG/pkKZvOgNiT5X9nk9yF5RPX5MlD4rXH8/XLmEPmJ1Z79qENm+KNVnvwC76jp/CDc/" +
  b"AkzZvushvr3l6IU9RIdVP3jWbD4fTHq+mUeTvcDzDzs5CkA/Gkszv/cl3L6In80+pxblvsGLaj9l" +
  b"AYo+JNKHv9Q9ob5Yohe/EHvNvOwmKb8wAJO+kc0UPli0Ab0MPvA+UIeRvpCnbT9+v4+8o94GP7AE" +
  b"3r3YsGO9fP+CP2iKhz1aC0a/azBCv4SnJL27beW8DHXzvjI6Zb+hHy8/KBtOP9nLxT5xPog/jsUD" +
  b"PxqIcz/YCOY+pT6xvWRjIz+Ka+++JOkGv509KT9FyWs+6vrqvlL4WD+0rP69s+QEv6r4rr4KBcC+" +
  b"Yuakvor8er4KF5Q/evFOP3ibP70v5Aa+0lZXPwT1dT8MAGy+jAGLv1Gzcz9Inmi+DGvXvj67Xz+W" +
  b"4Va+kTlvP++Piz7FByC/ZtH3vqlfWT+UShQ/yrpSP63gCD/N1cI9HoN2P2bZ+T61AhQ//nwVPzf2" +
  b"A74rLyA9AJZTui4KFb86ENC+Iyc8v/Y1az7PUBM/6IDSPGRYwL2R5AK/zHrWvqMxlr2w1Kw8HI5E" +
  b"v+KL9r4YuSU9hqtnP5pSNz85Dw8/fG1Dvy464b6wwzk+fhQFvnsgPT9aIc6+SdGXPk7Enr2UOde+" +
  b"05c2v5YWab/E5r2+1Fsbvvg9bj/YH7s9Ha6JvxAF6L7pz4S+e9cRvSoerz2hkyw/1nFNvgZDgr/g" +
  b"6lQ/WMkHvZC3V7/D5Ys+1EZqPeR2qz4C7EQ+NEA4P7lKaj9NfpW+ulAZP9DyZD/OVmg+tROkPiDd" +
  b"Fb1sbKW//IY3vmA8Jz9T8R2/lC9oP5y+Wj8QGI87kj3ivVXXgL+AkXE7AEqtOU98oD6m0XU/b4Uj" +
  b"Pr1s3z59iYo+8uhwPsJl3D6+3Q4/yO2nPcD3FL/bH6k+2KpYP16ZCD9wacQ9taeCv1RqQT2kg0i9" +
  b"mrbcvuVzED8+LNy+dRkzP4hmqr2vXfY+7Ex8PQb9276ghYE/RdwbP8pjJT9MEpY+fjVPPz5c8L0J" +
  b"rGC/BdRvPyrzjL427hm/B+TwPpQcTL/orYQ9cAucP1vqDj9CP/69xB15PK95Ej+LUzK/SYQPvwnq" +
  b"fj6jfhS/wNh2PrkPc76KOeS+fScWP5QECj/QjIc+bPVMPdVu/z74qom+ax54vwhFg7/IFC2/YCBo" +
  b"vFL3fz+Jf7A+i5qdPi78170mk2S+mpD+PRNWoL6Uitg+9nGdvbjmcj9Q1ww8EgX5vUDX3zuofEU/" +
  b"ABB+u2ZfF7+U4FY/LnKPvwlA476X/jc/djHLPURPSj6I8M2+ff4uPxY8TD9CD9U+ye+LP9Bfnz1s" +
  b"voS/m6swvw4kkj5MQlc+F2XKvTxUtT7GXqQ+vJKFvnFKAj43URO/C2dCv5q1fj0c05u+lv0svzSv" +
  b"zz2JK1Y/gh4WvmiUZj7X9EE/gQgTv+5gbj5+Ykg/XILSPsoXUD8uGwI/6AM1P8AN5j7H0JY98Cg1" +
  b"P6rVSz11E1a/OlmZvowY6D7qY0k+SNBTPYiTXD/4V8W9gKf8vPmvXD93LiO/ACcHO9XFYD9SEUW+" +
  b"7XqNPmIX7D4z+ea+BPgbP+/6J7/i4ki+yipOP3nINL8dZmQ+9Jo3P7ElKD+V3Qy/Qj0LvzalHz/q" +
  b"DjA+laS7vldqc77ThM0+6MwpP7BlR740xVy/+nUov1vIQb+4hDe/6J87vFi3iD33SFc/d+nHPWeY" +
  b"CT8NNKU+Blh0v2D4BT6E6HC/TVQiv0+iGz+6+z+/fIIRv8OhxT54eYY/1EItvhTlpz6GVNQ+8tQt" +
  b"P2H7yD7zJIa/SkBcvpHeJz5JrGs+aVc7vx5+WD90GoK+LeN4v03rBT8z752+Vv+nvkCevruaX5S/" +
  b"zCL0vpkmZz8YaH4+wGQLvR3CHj4+MnU+O1cWvuiCMT9gyrE+ICCVv1ox+T56NAM/oCs5vqE1mD6y" +
  b"1vk9VMlTPwyeHT9nJYM/YILTvnIa5r4CNgW/aJnmvsYPVT/oc/M+jowNP87qfr68gnK+c2L5PrOL" +
  b"cz1T3j4/Y+yWP1B5zb1uY7W+g+bhvu8gCz4l7Ww/zcMuvzuiML8U99U+WNb3vjpDpL6IEQw8tJmw" +
  b"Pfb/Wz/U3Ng+EMeZPjAGuz7GXZq+unMzv9Yyob6/uAC/JVdWv6inCj8jSvk+vDnAvmTtGL9JRb4+" +
  b"zyXtPlqwnT/wADu9RGvjvlAeiz422/2+oa64PkNgYb/wZOq+7sYWv3fYmz4usk0/UL/jvhgzj7+o" +
  b"qlG9VYcKPiJOX7/zNJ8/5kglP1gtPb+qtjo/2Nz6Pb5NWz4Ime++7WIpv8oLLT5sLys9Lg/8Pqn8" +
  b"CL52sTa+YIWGP6EaOT8mtNa+jyzHvi5LHD3WzwI/GrtOPxjSyb0UWBG/XYwPv4qtTr+FIQs/DE8x" +
  b"P/nVGr/fF6G8ouUGvkGQGr8TBhI/uv6PPwDHkr6AewO7yrHYPhW/7z7B3Ii+s3spv33+iD9o2cM9" +
  b"TJjIPg4ULT/9enW/WU4uvkj2S75ALVG+UFjBvqCeQj06CTE/yC8+P7rZET8iwUS/ffxjP/35ij/2" +
  b"rIU+qNEnv/Nkpj4wY6S+aU7GvmFYkT8IFeW9iBvZvqhfBb9sSBI+wHk3P0j4j74Kjty+blNFviSX" +
  b"DT+Wmz8/wHAcv+YV/r7v+RA/Zy5IPgBYBL5i34w96d9+vxCDYL+BdyM/Sxsxvigzq74qQTs/CT+q" +
  b"vpKJl7/kEJO+Jj5WPwpVET+BTBW/spEIPu/sfD9kPRQ/f+h+PoAZJr8TdAW/lK8EvxgNm70UG5Y/" +
  b"pMUWP2QG8j72BgK+2TFPv+hp/D4Rv5S9G33tvnhGIj+4tQe9MCZOveh76z4kInK/mANvvuY1CD+3" +
  b"8B6/aSMqv5V7E79ejDo/OFtMP+/9KL7qbJO+4fKNv7hb6D7zDec+Bt9lvwIB9r4Ys7g9uyO6PTtO" +
  b"CL84cB4//mWUvuFWB79f1zu/msCVvoCv+rsUrwG9shq1PcxN/775xtC+0wxjvycjjj4yX1w/n2s7" +
  b"v55mV79UVxg+RNc8PxKHDr49zeS+mIr0vIbphT7Occy+ou1gvh3Ldj8ldlS/jVuHv9fymL60gQI/" +
  b"XFJoP7zZDT9PaTM/TAJWP6phLD5SwKC+0lOCvp8SUb4UBhQ/dAmAP/ZJKD/AWDC8zNjmPkzRjT+o" +
  b"qRa+8gdHv9q5LD6pSjk/Cjq7Pvj6Ej+QPqG7tJg/v26LwD6cj9O+gJ9hvlz85L76OP0+0CnTPNYL" +
  b"er9iSCg/cnA9PgMXIb4Xo86+sCQLPxRhbD9oPBG/QrQoPmsed74ghn2/ayiyPpprAD9MoO89qOY4" +
  b"PwycMD+21Ho+xE5+vvdMRr9riFY/ko1ePpeFkL9IQEk+wGSRPPK4c79ydVW/QMk1vrWbaz+AmtQ+" +
  b"vsj2vkA5Yj4mbcE+GPu4PqtveD9x0aM+gMr0Pr3vTT7Gnj0/sC3kPXBGKr9abMM+yOPkPbKAVz9Y" +
  b"BBC/rn7ZPlLdaT8S0Vm/RGsyPrSIAr4YQzq/D+BFv5MKDr9LjHo/85uzPkcFAD9/+Uc/gGUgvzBz" +
  b"JL9IbI6/vAh3PpZIhD7tCaK/JtKZvgXLjz4zsbI9Eaj/vibKUD8haYI/KDTZviopMz/fYY++AKVs" +
  b"ve2aJT9Sdya/ACpsvmvKAT+S+Lc9FKkivaybRT8NMBI/YTS1PpTENL/i/I+/INx7vVDW87zEN5e/" +
  b"uNGDPfGtRD/FyCW92OZJvNJwxL4TkRO+BgspPXZTFT8tPBe/LhFOv3EQrz4uhQs/X3geP0JeJL9o" +
  b"SSy/QsRsPc/8p72bZS6+cHVcv2CgGr64/jK+2NCaPcqh9TzQ4W6+b3MMP6Dwbj7pKIG+xuSzPoho" +
  b"Cz/S5L4+9QUnP6NcED5JJmA+usD0PqhQfb1fB5a/9CLAvRhYmj1UekC/u0CBP7MIGD9AQXy/+Aq+" +
  b"PawL1T7AAXS/Dn2EPtAEQD9OeG6+rl0qv/usjz4wYzk/LTPpPm7ZCb7YCmW+ChZQP7Po374ewBq+" +
  b"cHGfPV57ur3aTW6/MMWrPaZg+T6N/NW+naJ6vq7nP7/aJAO+WgZRPg2erT5uPaA+84ZTPzpW3T1V" +
  b"yRq/hJb7PmQMZr2ez5u+9GegP5Ol2T7w8X2/7/sqv4WNBj/Nyhc/M0rivg7UJD+wuCW/VHngPQ0m" +
  b"OD/eaOQ9RNK8PgAqY7mT3Wk/tSntvexUqbxxn3y95v82vwBKL77h0Ty/cL7MvZYKyD4ambG+F6he" +
  b"vsicgr+UC+i+tAi7PgA+aL80InK+bCNkP+kbrz5piCo/kyujP2BoAr4Yxbe9mpqEP8CqEDwZHSC/" +
  b"Xo8Av/GezL0/LrM+hK18PjgIvj6EXcG+iNt1Pa7Blj9EZKi+uvuMvq6JQD/wmG49OCWLv1H8U795" +
  b"SiK+9+sov7t0Lz+H9ve++A0lv5O3nD56ivy+M0P0vgN+Qz4PhI2+uIoev5tODD8eG1E81BU0PF3c" +
  b"HT/OAv6+imRRv0Aw570AZ4886oVBPzGGLz9biLa+rgkUv2Kp6D7R8RY/eblxvxw1Gb8BeL69gO+G" +
  b"Ps1D5j76BB0/ARepPrCRDj9o+OM9TsJIv+eHNj/XDeu9QClGvzLjr7x4BHS/yLo2PkZm675gMr6+" +
  b"AA4sP23UDr+LicK+6PhUP8jty73PaVy/Kj6ovHyFQb/KKAw/LytCP9ZIir5B98c+uKlIP8A6yj7y" +
  b"H3s/D9eTPijjVL8a/wY/tKVaP/kNuT40L+s+HNO9PYboX7+6338+wLScPPakDr+3QUw/DJk5PkCh" +
  b"HL9NHEm/Pklnv4FgfD6CiBE/6bstv4uIdb8VuwY/JZ9OP1WnFr+jSQU+o2iSvucn9r7HGk0/hy8Y" +
  b"v5ij0L3jdRk/PDuivgC0vLr4Wac+QJejPuQggr7EFbu+MrzfPhf/EL9ESfK+vpTrPqSkRb4M+UG/" +
  b"afOJv5msZT5Osdq+if83v0s+Hj9I8gM+fEUGPwogbL7abMe+2rBBP5z7oT55f1A/W6BHPzoW5T53" +
  b"rWq/XsVJPi0kjD6BKKK9MCTbPddNqr9YVa29EYWFPwGQZT9CnaG+UnExvwrWZD/k95e+UOlRv5CE" +
  b"Qr8k0lM+Qmo5P1oxp7/UeWa+S7NfP53eDr4Q3sg9YqcqvUOBLr/PYg++forMPg01pT4bfvE+5j4x" +
  b"vrQmST8GAoo+7n8Tvw4gez+wmt++UGxbv4RB274VcTM+eRh3P5JnUD7lPg0+5Eh6vmZUm75qXnQ/" +
  b"OAeYPuxOVL/m3S+/13buPhUvHD+5yFm/6+Yav8tVPL+uv4y+d0LkvqHuAr+eagG/1zBSvyzmaT8A" +
  b"bZq7S/LLvo77Ez8efUu/c31Gv37Dy77Uvga/IK3OvnxOFD+IsZi92ts7v2pW2j60+gw9xX0nv9t1" +
  b"Kr/jwc8+EMnjPY1UDb4I1Gi/a2YfP3IvBz6EI5a+Ru01PyTuqb/E1Zo9I1Y/P+RX374vE7M+qeoq" +
  b"PhADDDzrQys/WtJoPlA8Sz6YZI4/kEz8vSD3Vr8xXai+Qncav+0jHb4RfpW+1xp8vh7f5b5FAqU+" +
  b"E9wKv2A+xTzNzd4+/m+qv2zQjr3j8e4+TmYjv7z7Lr+YVia+YqR9PoLn5z6Rt/Y+cg5jPyPgkT5W" +
  b"1QK/ZOFZvwAt2jpCyKo+gD+Cv3gXIb/irTm/dhQIv4mrQz8wQea+0yOFvyzKX74KfTs/nOfjPsOd" +
  b"rL6zUEA/5FIWvnlxD7+WVxg/GlVXvvTWFD+Q9A4/OLrqvi0tCj949xc/ty9ivyQnlT6cBmo+mFoa" +
  b"vrRzRT+HNRq/JnZtPhOilz2UlBu/cJn0vlhsAj5Qqcw9kcWkPiY/qD4ulkA+Io+WPooWDT4h/gc/" +
  b"nc3fvhxiXT7arpk9IjqFvwyW4D4uaiQ/zuszv3TUqD5PuES+Us27vjSQPz9P126/LCARv5KV9j2c" +
  b"Uha/GCKLPZ5i9z5j/QY/de1CP3aCPb9otjS+cK54PYGBEL8jVRo/lh4Qv1rDa77hyQA/wSmhvlej" +
  b"G7/UyDw+PEV/PwPPJ78HQa++BeO9PuONl78ZT6++5A0uvL9kq773ATO/J+9wv7Il9T5rMQq/T0aG" +
  b"vqrDXT+04+y+QIBRvg5Oqj3uDJS/OLobv+VvvT6+Nuq+9dwQvybMZL/glP8+gummPkFAlb/azEA/" +
  b"1E31PT3nMb8gnoW+zkNIv/sULb44TTS/bv7KPthCkj7RD7u+vj5aPXaUu748Hno+MPomP9siXz+5" +
  b"ZPQ+t9lMv2mcrT71A1g/5EBgvUyqNj/PdhA+aN4wv8K9Hz/e9k2+ZEFPvzdvd74wd0W+Qlp1PlhL" +
  b"f74fDok+Taw5PtUlv742xlk/xmaNPt/5376nqmI+kFdBPd9liL80Y8y+Zrw1PzyC8z1R+hw/Wj9h" +
  b"PtLMMr4jFQs/W+2qPigztL4hjU0+5BfzPtRQMj+0JhU/qtY2vyqTE7/YD4Y/JyVRP8fDbL9EtvU+" +
  b"/v+VP9j9Eb/8jfq+05J4vhlPpr6YC8C+UXsyvyiGKT7q9GM/cCR+P0GQrD7SBsK9NxY0P0qMFT4R" +
  b"zAQ/gWinPrJmg79MMRe/M34Fv94t177BehG+d4zvPKcYzD20PNU+eFN+P9PdzL53qxo/EvDIPrjs" +
  b"lj0wmKA/MoEeP4BWkjtah1C/4RinPjnmL70oVH6/RgPovJvsOr+QY3W+ygfGP76lAL/ANQU+Ov7I" +
  b"PphYOL/QaT0/eEOAv3P0XL/izkQ/TulXPyILKD9XPiA/Kho7P1R3Fj7yp1W/eaKMPqQ9Sz74ZSa/" +
  b"TA3RPjMnCb8W3VW/NEjHvkuoJb+6r+C+fLoYvzKi+j7cUXc/fU0dP1Tuir7yaf++yVcGP2iAGr+g" +
  b"u5m+viEGPYJ6HT7qsG8/JDjBvb9WOT9gjOu9CecKv5TIjT7enne/i9GUPnvHED6Zm2q/Yk/fvnfu" +
  b"AL/PVsW+H+UuP67jQj5hU68+eh1iP7y6DT+6tgE/DNQpPsJEOT2Y33Q93a1MPwGOLz/UPi2/UgNb" +
  b"vxNSM754XSq/bt8RP7CG9j1lwKe+vSG4PrRBiL/Yq989tmlePfJBBL/6tO8+A7KNP3Ryy76A+Hy/" +
  b"e7X2voQ9Z78tAoS+gdZBvuDWvL646Nk+LuJpPzOofj/jMgE/Cv6NPvZ73r7IoWE/7onDvtLqYL49" +
  b"w2I/O8OzvliQlz8Y3L2+VTdYvwQq1T7XOTu/eB2ovu5jKT8gUTe/oP2pPt8WvT7a3oy/YEonvwcK" +
  b"274t614/9F01Pw4OXL5F7kq+JOwvvyjVFz/3hww+oz74vUZQ4r0C4T2/OL+Av0w74z2+T+Y+8eVq" +
  b"vwmJZj9i90G+4E47vVrwrD6PN9m+kKtxvzLDvb5cFqo9x7x9PwX9uT41KVy/6NxRPzyHA789U/i+" +
  b"VjayvaDFjz5cbQI/MgS6voEyqL2ctaO+g4/evgnRiL+xOSe/sVoMP7djLb8HLz+/doxtv3XavD68" +
  b"opA/c5VDv9rkCz6ledU+rIOLPuT+Vj/YvUQ/QA/cPs4wAL/2mUo/6SOAP3keqj76sVm/7GCQvixI" +
  b"Ur4Yv0+/XgtbPmdiir/8KFa+gV9QP788sr6z5GI/5G/evft4qL3U1eU+cm8Nv04g4j388O8+mKjo" +
  b"PQGyXL5Ogzi/5FhCvxt8qL5gXzM/9EunPPr8VL8eXg0/VAr6vrhyqT2D5pc+1UBJv4xuBj8bU1U/" +
  b"AvvQPs88dL5xMzu/arZbv4AgSDwfLSc/xDk5vUikjz7gOHu+qXFtvtD/az+qGjs+tFVMPasiN79i" +
  b"BwS/uGAxP6V5eL0HUEw/ch//vnwvzb5CoFw/FEYFvooEXL2wnOO8/Nxxvu6IGb8f0r8+0O09P/A6" +
  b"K78y668+Rvg2PsFd9b7/zy++ADsVvwoMoT7DMgo+rMxIP6RDFz+pFwi/RLtdP70F/76eu/W+oGaX" +
  b"vrpEhb8cNJS+VMrFvWCTCD8QMp0+oDDoPXSBPb9/HBW/3XNBP3NPWb/qyvC+RAAOvy+1yD4WG98+" +
  b"+w9QvVszRb1g9549lIOXP36i2L6CbwG/KFGpPpRkxb4liD0/7HQlPxsOZD4rGFc+QLRRvw7NsL6D" +
  b"U3o+FtV6v3q4DL+rizU//qfBPfR7hL79hKk+NuAEP8q6nr4Ca7c+iEARvsFbib9QjUK/uLwhvtSg" +
  b"kL726Em/imoyP3L1Dj8tZ2S+IvlwvoAN076GFoY/Nv6uvtDg7jyAkLM+wfvaPqEQAT+aKVq/pA4E" +
  b"P+Pw6z3mBt++PArBvmx74j7mv3++aqy3vsy1Sz/y0Ne+HMz4vq4s9b36OKK+xP14vjMk1b5Ng08/" +
  b"WoleP/w3Xz/w0jM/mAmqPtyScz/Xz0O/aoyfvil0b75jWkG/d+TQPSV0jL/oqAQ9PTzfvgwl+75m" +
  b"K3I/RokQv8rPXr9MP7W9xjcLvomnFj+JNKO+oNg6v8R2lj98R+Y+G1rpvnGGDT9EV3E8JzQcP+N9" +
  b"Sj+chpE+LlSBPvlZLL45Y4O+LHuJvyY6Mr+kG1u+AMhbvpNW7j5hSx2/qH0yvopEmr4erCa/wA0A" +
  b"vgxDbD7+1k0/xAgiP8IOej+gOSI/cjtNP+TeXT8zwGG/w9XfvlN1lD32xwE/0CR3PXDlHL+7e10/" +
  b"e4DIPuSTEr/oQ5a+VKw0PkQ6ij5ZM86+V3u+Pswt4D7Sdy8/UA0fP7IkTb8pDqS+pO/pvgTtTL98" +
  b"dZ49qqTlvkk61r5uk5U+fQubvuczzr4lbTc/oBgSPGyd3zwn9WS+R6Y7vzH0ZD54lVO+mlCcPs3p" +
  b"ND8m3/i+W3rYvrQT0T0ObB69VszDPhbeGz9QL0e9XWEBvm0iBz59IgQ/65HkPpgDDr9xEBe+Sod6" +
  b"vredQL9BW/s+zJL/vVZdmb+wyjS/W2OZvyi6xj2JwxM/uGNLvr9LK75aPGC/Y1KdPXONOr9wlaK+" +
  b"/qoTPxsuED/863U//EpHPwJOjD5OWWS+pM97PkjOhT/S9lA+AU8Rv3t2Hz7cpTS/yqQhPsD++j7D" +
  b"+dI+bQ0oP82glr7YBV6/kDROvyMfRj/Pszo/sJOBvVc8HT8ovgU/EB2CPpifXTwbUkc+PdczP0YF" +
  b"GD869f0+QB8mvxn8U7+6sfk8Pq+Ovb5aOj+MKEc/hnf4PgiIvz7Yq/O+1z90vyBlQrzq1vg+3e8P" +
  b"vhT1V753ak0+mlQiPuGMPr+JCn6/edhxv9j3ib7r1kU/aMl+PdBFXj3MJ6s+KvVIv1cDOr6CjJM+" +
  b"js5+v5TMyb5fZ+8+FKFrvMCAKD/0kcg+MTHOPggKtL0BSom/xN+5vWAcCr6S7Yg+Cn07Prm6Kb8p" +
  b"pAc/TsbKvtWi/L5hujE/a/79vrpS1L5Q59s6+2SzvlSHSj98o/0+qTcAv5mhlb2pCcq+aMrXvjw/" +
  b"ZL6r/x0+PEiKPuhIVr8o6Yy+M1zePvxUi74oR2+/cLb1vpQ9hT4PwR6/BIR8PUGSQj8OZ9k9bXSc" +
  b"vgkpJD4eq8q+5Lp6v4QhGb+UvZg9dMVyP/RQBz7aQUC/qUERPqXSiT9jU/m+8640v6CcC7w/Rna/" +
  b"QJjmu45ypj4+G4K/WPHmvBLwlj7D2IG/PfQRvkFXeD74LYi//qXOPuDhl7wzeZ2/LsWvPhUHjD54" +
  b"tJK+YxOevZ25I70Hn0S+IdE4v7o3+76u0Bu9RhR0vreAWL99VTe/ji7KvufeNL9gedm9U5zjvTNB" +
  b"9L4yvYG/GRpWvzdvPT+H2b6+YwAkP2swVD8OPuA+iNWNPX5hTr99rYO/mPcdPdZ/Mj+OCho9TUhz" +
  b"P/Mchb7lECM/0OQiP9b3ZT/mGV6+YPnWvm2Iqz+qwKA+qpPavmw0PL+M8v++oXkOPifxFD4GZJO8" +
  b"sY+6PrlOu77QExM8biaLviLc376nJWK/iAsJv8bcHT9Ndwi/3xJGPs7t/76QLWq/aG84P7bdIL7E" +
  b"Nj+/yu8Jv+r68L4k2QY/g8kIvoyAFL8At+E9kxlqv0p+eL/3z84+ygEbvtc/c78j5AK/ytUgPjLC" +
  b"Sj98m6G+lLoSvzv6jT8bfL++iMoDv7mWUD+LHpm+pUkVPwD2uLxyP/Y9wKvUOwa5ib+aZH0+PoMj" +
  b"PiAOqr+k4bS+nxRrP9N8Cr8kLSK/lMMyP1rivj6AS2e6Uq9sP2wrp77TILi+eNCsvkoA576014I/" +
  b"ba+EvYntur7YUT4/3vFaP7qOur2XEOG+o1T/vsmiKj+EPfS+FoAGvxWeHz90UE4/UHRvPviOZL/P" +
  b"Ido+Vhchv7b8l76MHpG+9ETFvouNn76YoDw/fjOFvnzBCL5SvCI/1Gpmv1iSOT/7C/u+Qw2Dv71L" +
  b"gL1NLHS/gNRhvecoCz8GdnW+G/iDv6i3Zj2HeU4+ls2ivTggiD7oUoS/E5CvvZKlXTzMdZK+okkY" +
  b"v24BHz6FX9u+RrUMPhpNxb6wDGq+dq3RPp47W79dLgE/Edllv0lHQL/c3+C+xpAXv8vrkL7wuda+" +
  b"yM1xvvVxnL7Cl5K/qocOv0brBr+bSzW/GSkkP2V4aT4WNgA/UJKvvlFZjb4qVa++KG3VPk2XGj9y" +
  b"fVq+XDEvP9dBJT9pirE+2DtSvhfzOL8gP4K/ZFBbvcAO9D6/ohI+AFIcupr2Kb5YhCO/Ytz4vZSX" +
  b"A79eQAu+tywaP2ZE/72AJ20/Y3u9vTwSQD9qBL4+eL/VvalQhD/At/A+pHncPq2WDr9kbbW+X7cT" +
  b"P1BQ0761i2+/uggjv0ytmj7sv5+9nkdpvhA2Zb0kGwS/buxSv5gxYr6Kzcw+2Ml3PkHTBz+uWTO/" +
  b"GrTovlxVWD8aXtq+N0I/v2yhXb9AhwC+wJd7P4OvSb97Zt6+6twrPxJvEb+UIHC/2fqGvt58Cj9d" +
  b"UCM+pps9Pij6Cb6sEqI90lpJPpA7Vr8ifyE+OOmvPFB1er/b8nK+6BS8vqEVpz7Uc4Q/3Bw/v4jz" +
  b"xr5FXSI/5MxAP0DGFLx+e549XdzXPghXbbvhhog+mNYxv7WvST9s2hw/6AnivlA4ej038di+Iv2l" +
  b"v6Bp2bzo6W0/UCoRvstG3r6qrow+CU17PykPNj8TTBc/0E2evow1Y71Usrw+wCU/P+DoEjyctZq+" +
  b"wurTvfq0ir9oPJO+OKvbvT/Gjz7WBoI+3acev0wcAb+aCbM+H4tWvojwJb80ty8/sIxNPiIgkr+4" +
  b"jUG/uJMVO03HB7+eYzi/jmlhP69pyr7A0re9tfUqP/4iHD/ldRg/mDoBv6BYfDxiV72+/4Rrv29O" +
  b"Zr4qE3c98pGzPqAXYD9QrKi+fxdVv6F8Xb/iDS++gzw0P2pGBr4d4My+evWwvty47j73+Eo/2Lye" +
  b"vrrc0L3qpsk90wckv4qP576HwS0/MhDiPpRwaz3za1c/kjJgPn+ECr+aiAe/5o9vv+iFyb5bfjk/" +
  b"9DIpvzzEUr6O0S8/8EuavgSiXb+svXs+/8IzP4ANGr+gy0k/pF8fP5dYCr94C+2+wDFcPlVbEz+C" +
  b"I20/noZFP9hfGz/odzA/chItP0AIez9vDng/wJiEPw0MBz++5mM/TOUgv+hbcb33S5k+GszoPu/J" +
  b"0D5240y/3MZrvzxCSb8lVmI+zXfTvsELWz8a35g9WocKP+RjGj+P8wo/azv8PsxJir+gHuy9SPyP" +
  b"PKwGLT/85zQ/DP/TvqwAFT5+eNe+yfvMPlxtkr602As+/NSLPyLuBj/QUnM/QdsBPwFDPz6YazA+" +
  b"q+DAPsjk472CSCg/yy2IP4OXvj4ou/a+vMmVv8wIXj4BcBw+XJrrvdznWz/4pRY/kM5UP8dNpr45" +
  b"LBS+9EmDPwftJD6j65A+Js4Uvb7KET7aJ2U/d4yHP57iRD/uJhO+br+cPvqHrL72lly+QydbP0KH" +
  b"Ij7obhK/6oQRPurYej/cmII+WL8mvzrklT5ewbG9fgVCv4mddz4wkCW/7HSCv2Thz76CmtW9DNEz" +
  b"PbQfuz3gkgg/UqVpvtstF798cA0/s+tavmwf3L1AEu4+Ci0XvzmUTj8Ru7e+Lcfkvm8C0L2ywJA+" +
  b"p3niPk98lr6HwCU/Tvi0vtGuDT3vE0A+hI5hvhtSnD71WXg/mLw7Pw3f9z4wzqk+WJ5TPwaRmz7D" +
  b"eoK+LplbP9YatT6cb7k+r1dwPpdAJL/ieMg+/jeCPwohDT9tiD6/BVGpvja0VT80yoG+e1eaPhrn" +
  b"MD9WxQG/xwU8v/B89r5WCRM/5wkhPw530D7GE7i+85uMvtRRKr0A/jQ9P2XgPmQaXz5HjI8+CYTP" +
  b"vuhEdj5swse+7r6uPuGW9b6iTJA+4MqqPSiCZb+77DK+f6H2vkrCjr78MEi/il8NP6G5PT7DWJk+" +
  b"/KIXv/7kZT70qOo+HTc+vm13iz+Q15Y+PUB6vq+Wjr0cmaS+TnxdvqKEkj3poBM/KIRlPtp7dr8Y" +
  b"nk09b0KvPtS8bT4A6RK+Lr/gvi6nUT6iPwk+tPu8PT6Umb6E97c+Lkq0vpOQDz+2MN0+z1MlP2RT" +
  b"AT/R22C/jpcEPlT9Yz85C2s/4h/mPucBK70srGy/b0hevqA4CL+/dHO/8E4oPmRJXj8iJow+N5du" +
  b"Poi5R720NWW/s9ozv+7Fgb658D4/MusGPUZoDT3SaUq+4CvMPAKmiz/HKjS/A1yjvrrkYj2+6u09" +
  b"SFVRP5hmfL+76vu9+Rj6vrD4TD2k6R0/RIwuvwAHlT4HoM4++h7rPh7sWT/jnWA+I1g/PyQjs71a" +
  b"8tG+Mo5aP9jMaDygXHA91bz2Pqg+JT9c54Q/BUjDPmD9Bj04wxC/JM3lvvJBQz4Wjzo+QUZPPk5U" +
  b"7b5nLs8+LEdwP3LiOD945wC/3xznvmmbur1wu9O9aNtnP2j+lT5lWoM/0Ab5vAhueL8LVTY/i7R6" +
  b"vpWIBz6cvBK/tAvcvV+WLT8wyby98h1EP78DLr6qmU4+X5lRPw2mUj9C7gW+Uk8rP3jGsr2e5Yy/" +
  b"gOA3P2AwSbzDOA+/lRDqvUFfnr56yYs+g2NRvc2B8b5J5mC/8c2AvmBpBb8k1k++aPGDPyLOib0s" +
  b"tlK9CIojP7q2u76CVL++o7+1PijoZz4UqFc+kMXcPkIgob6e8Ee/3rt0PlLD+b5mg1e+0C6SvJ+2" +
  b"Eb8NcAA/615Gv7smWb/te3i+UDE3v79e875J87A+fdk1v2szjr570H++PuK1vsUpPj8muoa/3piC" +
  b"viHBOj88eFO/x9bEvkW+LT/28nA/ApqSvnBYT79zaAs/EAWqvk4UH782G8m+dbUuv8kEpz4vulQ9" +
  b"oJSWvs1Jh7/FRIM+DzxqPoHxHD/w/JU+eqOzvdi/Jz7VJ42+yZCOPkooVr8BXRQ/1sEav0xhOr8V" +
  b"hD4/WC9qvnYmdL9ysYo+YLz4Pn2eFT8AubC+sE8ov/7SCT/WdFe/CO2HvjSJc7+q+NQ++EjFvnbk" +
  b"qr4Qgx89FZUVv8bU0b4oHl6/ZYUqPlZj8b5E/j0/UFNvPDgJSb9/SV8/9wOUvjT2H78+IF2+0q0o" +
  b"vwZFDb9lCn6/6iMTP+AeMj+5HHa/CyIHv7mqDb8+vqw+NBJ6PQUz/75ySRi/2S1+v3axtr5Zaha/" +
  b"huiMPj/I5D4gDB6/lZYav/p6h79sWo0+zvcTPqM7r75yR3e/cHkqvoowbz+ohVU9/ZBiP1DayL1L" +
  b"LiC/+ESiPDpOU788ak4+HZIqP0ZTID++eUO/csgmvtCnQz6nZo6/1iZGvag7wL7mmaS+L7QTv2Jm" +
  b"eL/ISDA/NTbFPjPph7/sMZA+vLCcvlxbYr+CNfY+cLDJPij1UL/OPNm+3f1zP6dwn76kT1S/wgQN" +
  b"vw4BLT5ulB89khM2vsin2TwL7QI/yuPpvdqkQL+0ieI+6n37PqrcC7zKeHS/XOVqPgdrhj/mQRa+" +
  b"8IpjvA6FvT5Af2Y7Ja4QPzKFIz7awiQ/t1wiPy8Afb++0BI/Uha3vpftgL/G7YQ+WUATP/KwGz/y" +
  b"lzo/YQmCP2BRaT94hBk/bgZjPUmMcb3L/eM+IO/lPhfV1b48w9s9xQ2DP2hteL0wKlO8IHwjvx6h" +
  b"B7+0UWK9FNBKv1hojT4RYfy+Uosmv+MuO79g7F6/OFzxvjweQD6J9eQ+ETfnPUBQYTzsC0O9ItAT" +
  b"v+yECr/PNDs/0xBUP7J07j4/ITG/9raUv/x9a75/uyw/7HvUPooKqT6UnTQ/AEDDvgqFZT0lV5A+" +
  b"v7Vkvxr7P726G6y+P1iOvsN5wT6stq89tv1yP2bS1D7glak+hz4aPxytmL4aeTu+sWI/vyAqc79H" +
  b"vhm/QNAhP/l7pj2Izqs9EHAKvWTgpL8UGU2+zjXcPnX0hj9gIyc/ggRhv+ajA79clwq/oskrv5IR" +
  b"mb8ydO4+fKERP64+i704IWY/MFwrvsMQDr9UZxs+ouYwPzDn677rYVu/HOyFvhDHW7/ufjW/kA3W" +
  b"PI4ZTD5lsS++bWw5vwtKBr82RBa+uTgCPwb0aT/m5wA/UOSGvEejJr/dRnm/2Oawvr8usj79IRs/" +
  b"PS1zvh4U7T5DZDs/Lj0Ov4Bnnj6qGly/QluQv5OGmT6OYFu+LpHmvn0f/z5gJHI/yRwfP3qBP7/K" +
  b"vNi+EYBFP36r8T1EaVA+ernUPlq9ez/gd2s9C8uxPoDEFj8F2z+/nVgiPnYMoz2qpH2+WZc2P2Zr" +
  b"oL4hkS2/zEnZPpB8C76OCmC/p5Uyv95aHj//D0U/Wn+MvoDNT74KuDq/xuIjv3xn1j68BTK9dAVX" +
  b"vwpQaL8jmWa/SlA8vxPtjj42kXC+nHqmvYwdiD/6HeE+f31UPjTfbj6YyBi/M997vzKuIz+Dkj4/" +
  b"JOqDvgbPhT46FlI+74usPqr6gz2G8oa+dgkAv3otG7/47CA+3AipPqbThT8MGAy95tYzP9SSAD6K" +
  b"e1q/+A5VvyR2xL25nRY/g+OJv0gwPL+5Oqe9US2xvvmVB78z4gC/KPpvvy8sBz+/Pow/pdYLPx6E" +
  b"FL+Qrkw9fGIhP9v3QL/MZ50+mI2svaRmv75AUXy+jLTBvrrSnT3Q56g8QGAuv/CDc79Ihps+ryp0" +
  b"P/gqnbxDvwq/FE3NvoUI8z23rb++HJUYvx0TWT9uphs+JNhJPlzFkT2SW1i/K6lcP2PL+j7Do4W+" +
  b"4yH/PvqZhL6PRrq+clqMvrrXLb+atQo+AN91PzClzrwFhYu+cRljP9QAvL65XiS/+H9NuyMWX78k" +
  b"Rsg83gcqP0RciT+swA+/tEenvXGz7D3Xh+M94dwcP0bdCr8OZLM9edgqvj2BX7+ZXoK/8KiXvCCC" +
  b"DL/MX32/tFFOv/nvX78yJjW+vWKnvudRWb+5ET6/4PeGvzDZ1747tHI/fg1IP0j6m71Qp1K/aBeb" +
  b"PR7nuD6rMUo/wnMOPmiPQ76GRyQ+Nr1qv2RrnT7shHs+uAqQvn57RT925J0/dyfIvtSJEb9cyBK+" +
  b"Eo5/PrX4CD6vVMW+jSR5P75uAj/6S4O+kPgIP8TF5j4oAB+/PCijv6wnOz4QgEY+1PiIPgieXj+6" +
  b"F00+hPV4PwL8mj56hNq+QKjgvVYfKL+sSjW+XuMTv10Ub78uTg2/cHvhveEGNj7rcMc+tkx0PzAC" +
  b"mj68YQk/oI9cP0Lr+b6BSGS/WvhEvyxe+L4IIus+gVfePjnGEr9YG4O9eNaNP/e3Ij/+AJc+wIFm" +
  b"PwTxbj/UDUK+RkzbvpRGRz/WoyI/0FbAvdgm+r5cIVg+oPUDvykHGL+HsW0/mnATvxrNNb/uJ2K+" +
  b"DzNCP+q/Yj+VgSo+d4vSPkl8g74eWvq9VZKKP8DGV75rU+q+KNEcP3LvOr/WdSO/MhlFvxBpRr/k" +
  b"mQ0/trjAvgAnm7vmvTA/nsDjvmrgTD55Bpo+qCnVvmu7Gz7JOzY/O6dWP7bKIT/gT7G8JSR+v7Z4" +
  b"FD6Wwoo/80IGP+M1DL+Scxi/5laqPpl19D7SYHo/4bYuv9B8sLzIulU/JF/vvhSGZj7swew+y4Kd" +
  b"Psc7ST/kMhq+EuRQvuU11j6Ae4A53rnLvtbaMr/K7yI/taEVP7NEI7/VsiK+gDPOOwqOar4aALG+" +
  b"LpitvqyaoL6Z+yO+Btu3Ps5nKr6g/DG/Aou1Psi3sD+yvBO/KsqnvqqUIj6kTZS/8+CCPiZdWL59" +
  b"QV2/FboTv4ZGGL8prEE/kHACP+QDST+YojS+2Mi7vnsXEz9S2Ao/oPj7ParMQb9j2ra9Mo6Pvsef" +
  b"Zj/Wr7w9Gigkv8k2rz4cSIE/AODvPLCXmr/gmLA+u5YfP2mbyL7ChBo/njFKPtJ2Xb/Ndxe+Lik8" +
  b"v/hEwL2PbNI8yDSgvJXzAD42g5c+vH/9Pg=="
///|
/// The linear kernel against a numpy model of FFmpeg's x86
/// `resample_linear_float_fma3` (eight fused-multiply-add lane
/// accumulators, asm horizontal reduction; `scratch/audio_fx/dump_lcg.py`).
/// Input is the LCG signal of `resample_v128_wbtest.mbt`; the first 4096
/// outputs depend only on the first ~3770 inputs, so the flush tail is
/// irrelevant. Bit-exact on Float.
test "swr resample: linear kernel matches the numpy FMA3 model bit-exact" {
  let n = 8192
  let x : Array[Double] = Array::makei(n, i => {
    let mut s = 0x12345678U
    for _ in 0..<(i + 1) {
      s = s * 1664525U + 1013904223U
    }
    s.reinterpret_as_int().to_double() / 2147483648.0
  })
  let r = SwrResampler::new(in_rate=44100, out_rate=48000, channels=1)
  let first = r.process([x])
  println("process out len=" + first[0].length().to_string() + " first=" + first[0][0].to_string() + " second=" + first[0][1].to_string())
  let calls : Array[Array[Array[Double]]] = [first, r.flush()]
  let got : Array[Double] = []
  for call in calls {
    for v in call[0] {
      got.push(v)
    }
  }
  let want_bytes = @libavutil.av_base64_decode(lcg_ref_b64, 1 << 17).unwrap()
  let want_n = want_bytes.length() / 4
  inspect(want_n, content="4096")
  let mut mismatches = 0
  let mut first = -1
  for i in 0..<want_n {
    let b0 = want_bytes[i * 4].to_int()
    let b1 = want_bytes[i * 4 + 1].to_int()
    let b2 = want_bytes[i * 4 + 2].to_int()
    let b3 = want_bytes[i * 4 + 3].to_int()
    let bits = (b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)).reinterpret_as_uint()
    let want = Float::reinterpret_from_uint(bits)
    let g = Float::from_double(got[i])
    if g.reinterpret_as_uint() != want.reinterpret_as_uint() {
      mismatches = mismatches + 1
      if first < 0 {
        first = i
      }
    }
  }
  if first >= 0 {
    let b0 = want_bytes[first * 4].to_int()
    let b1 = want_bytes[first * 4 + 1].to_int()
    let b2 = want_bytes[first * 4 + 2].to_int()
    let b3 = want_bytes[first * 4 + 3].to_int()
    let bits = (b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)).reinterpret_as_uint()
    println("first=" + first.to_string() + " got=" + Float::from_double(got[first]).to_string() + " want=" + Float::reinterpret_from_uint(bits).to_string())
    println("got[0..3]=" + Float::from_double(got[0]).to_string() + "," + Float::from_double(got[1]).to_string() + "," + Float::from_double(got[2]).to_string())
    let w0 = (want_bytes[0].to_int() | (want_bytes[1].to_int() << 8) | (want_bytes[2].to_int() << 16) | (want_bytes[3].to_int() << 24)).reinterpret_as_uint()
    let w1 = (want_bytes[4].to_int() | (want_bytes[5].to_int() << 8) | (want_bytes[6].to_int() << 16) | (want_bytes[7].to_int() << 24)).reinterpret_as_uint()
    println("want[0..1]=" + Float::reinterpret_from_uint(w0).to_string() + "," + Float::reinterpret_from_uint(w1).to_string())
  }
  inspect(mismatches, content="0")
  inspect(first, content="-1")
}
